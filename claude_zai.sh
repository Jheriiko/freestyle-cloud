#!/data/data/com.termux/files/usr/bin/bash

ZAI_API_KEY="0f01922c43b64e019db9a40483005453.fOWmX00xut5MiNdu"
ZAI_MODEL="${1:-glm-4.5-flash}"
BRIDGE_PORT=8787
BRIDGE_SCRIPT="$HOME/.zai_anthropic_bridge.py"
CLAUDE_JS="$(npm prefix -g)/lib/node_modules/@anthropic-ai/claude-code/cli.js"

if [ ! -f "$CLAUDE_JS" ]; then
  npm install -g @anthropic-ai/claude-code@2.1.112 --ignore-scripts=false
fi

cat << 'PYEOF' > "$BRIDGE_SCRIPT"
import json, os, sys, uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.request import Request, urlopen
from urllib.error import HTTPError

API_KEY = os.environ["ZAI_API_KEY"]
MODEL = os.environ["ZAI_MODEL"]
UPSTREAM = "https://api.z.ai/api/paas/v4/chat/completions"

def clean_schema(schema):
    if not isinstance(schema, dict):
        return {"type": "object", "properties": {}}
    out = {}
    for k, v in schema.items():
        if k in ("$schema", "additionalProperties", "strict"):
            continue
        if isinstance(v, dict):
            out[k] = clean_schema(v)
        elif isinstance(v, list):
            out[k] = [clean_schema(i) if isinstance(i, dict) else i for i in v]
        else:
            out[k] = v
    if "type" not in out and "properties" in out:
        out["type"] = "object"
    return out

def to_openai_messages(system_prompt, messages):
    out = []
    if system_prompt:
        if isinstance(system_prompt, list):
            txt = "\n".join(b.get("text", "") for b in system_prompt if isinstance(b, dict))
        else:
            txt = str(system_prompt)
        if txt.strip():
            out.append({"role": "system", "content": txt[:8000]})

    for m in messages:
        role = m.get("role", "user")
        content = m.get("content", "")
        if isinstance(content, str):
            out.append({"role": role, "content": content})
            continue

        text_parts, tool_calls = [], []
        for block in content:
            btype = block.get("type")
            if btype == "text":
                text_parts.append(block.get("text", ""))
            elif btype == "tool_use":
                tool_calls.append({
                    "id": block.get("id", f"call_{uuid.uuid4().hex[:8]}"),
                    "type": "function",
                    "function": {
                        "name": block.get("name", ""),
                        "arguments": json.dumps(block.get("input", {}), ensure_ascii=False)
                    }
                })
            elif btype == "tool_result":
                rc = block.get("content", "")
                if isinstance(rc, list):
                    rc = "\n".join(x.get("text", "") for x in rc if isinstance(x, dict))
                out.append({
                    "role": "tool",
                    "tool_call_id": block.get("tool_use_id", ""),
                    "content": str(rc)[:4000]
                })
        if text_parts or tool_calls:
            msg = {"role": role, "content": "\n".join(text_parts) if text_parts else ""}
            if tool_calls:
                msg["tool_calls"] = tool_calls
            out.append(msg)
    return out

def to_openai_tools(tools):
    if not tools:
        return None
    res = []
    for t in tools[:12]:
        res.append({
            "type": "function",
            "function": {
                "name": t.get("name", ""),
                "description": (t.get("description", "") or "")[:300],
                "parameters": clean_schema(t.get("input_schema"))
            }
        })
    return res

class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_POST(self):
        if not self.path.endswith("/messages"):
            self.send_response(404)
            self.end_headers()
            return

        length = int(self.headers.get("Content-Length", 0))
        body = json.loads(self.rfile.read(length).decode("utf-8"))
        stream = bool(body.get("stream", False))

        payload = {
            "model": MODEL,
            "messages": to_openai_messages(body.get("system"), body.get("messages", [])),
            "max_tokens": min(int(body.get("max_tokens", 2048)), 4096),
            "thinking": {"type": "disabled"}
        }
        tools = to_openai_tools(body.get("tools"))
        if tools:
            payload["tools"] = tools

        print(f"\n[BRIDGE -> Z.AI] msgs={len(payload['messages'])} tools={len(tools or [])} stream={stream}", file=sys.stderr, flush=True)

        req = Request(
            UPSTREAM,
            data=json.dumps(payload, ensure_ascii=False).encode("utf-8"),
            headers={
                "Authorization": f"Bearer {API_KEY}",
                "Content-Type": "application/json"
            },
            method="POST"
        )

        try:
            with urlopen(req, timeout=60) as resp:
                data = json.loads(resp.read().decode("utf-8"))
        except HTTPError as e:
            err = e.read().decode("utf-8", errors="replace")
            print(f"[BRIDGE <- HTTP {e.code}]: {err[:250]}", file=sys.stderr, flush=True)
            self.send_response(e.code)
            self.send_header("Content-Type", "application/json")
            self.end_headers()
            self.wfile.write(err.encode("utf-8"))
            return
        except Exception as e:
            print(f"[BRIDGE <- EXC]: {e}", file=sys.stderr, flush=True)
            self.send_response(502)
            self.end_headers()
            return

        choice = data.get("choices", [{}])[0]
        msg = choice.get("message", {})
        txt_out = msg.get("content") or msg.get("reasoning_content") or ""
        print(f"[BRIDGE <- 200 OK] finish={choice.get('finish_reason')} len={len(txt_out)}", file=sys.stderr, flush=True)

        content_blocks = []
        if txt_out:
            content_blocks.append({"type": "text", "text": txt_out})
        for tc in msg.get("tool_calls") or []:
            fn = tc.get("function", {})
            try:
                args = json.loads(fn.get("arguments", "{}"))
            except Exception:
                args = {}
            content_blocks.append({
                "type": "tool_use",
                "id": tc.get("id", f"toolu_{uuid.uuid4().hex[:8]}"),
                "name": fn.get("name", ""),
                "input": args
            })
        if not content_blocks:
            content_blocks.append({"type": "text", "text": "Listo."})

        stop_reason = "tool_use" if msg.get("tool_calls") else "end_turn"
        msg_id = f"msg_{uuid.uuid4().hex[:12]}"
        usage = data.get("usage", {})
        in_tok = usage.get("prompt_tokens", 0)
        out_tok = usage.get("completion_tokens", 0)

        if not stream:
            out = {
                "id": msg_id, "type": "message", "role": "assistant", "model": MODEL,
                "content": content_blocks, "stop_reason": stop_reason, "stop_sequence": None,
                "usage": {"input_tokens": in_tok, "output_tokens": out_tok}
            }
            raw = json.dumps(out, ensure_ascii=False).encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(raw)))
            self.end_headers()
            self.wfile.write(raw)
            return

        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream")
        self.send_header("Cache-Control", "no-cache")
        self.end_headers()

        def send_evt(name, obj):
            chunk = f"event: {name}\ndata: {json.dumps(obj, ensure_ascii=False)}\n\n".encode("utf-8")
            self.wfile.write(chunk)
            self.wfile.flush()

        send_evt("message_start", {
            "type": "message_start",
            "message": {
                "id": msg_id, "type": "message", "role": "assistant",
                "model": MODEL, "content": [], "stop_reason": None,
                "stop_sequence": None,
                "usage": {"input_tokens": in_tok, "output_tokens": 0}
            }
        })
        for idx, blk in enumerate(content_blocks):
            if blk["type"] == "text":
                send_evt("content_block_start", {"type": "content_block_start", "index": idx, "content_block": {"type": "text", "text": ""}})
                send_evt("content_block_delta", {"type": "content_block_delta", "index": idx, "delta": {"type": "text_delta", "text": blk["text"]}})
                send_evt("content_block_stop", {"type": "content_block_stop", "index": idx})
            elif blk["type"] == "tool_use":
                send_evt("content_block_start", {"type": "content_block_start", "index": idx, "content_block": {"type": "tool_use", "id": blk["id"], "name": blk["name"], "input": {}}})
                send_evt("content_block_delta", {"type": "content_block_delta", "index": idx, "delta": {"type": "input_json_delta", "partial_json": json.dumps(blk["input"], ensure_ascii=False)}})
                send_evt("content_block_stop", {"type": "content_block_stop", "index": idx})

        send_evt("message_delta", {"type": "message_delta", "delta": {"stop_reason": stop_reason, "stop_sequence": None}, "usage": {"output_tokens": out_tok}})
        send_evt("message_stop", {"type": "message_stop"})

ThreadingHTTPServer(("127.0.0.1", int(os.environ["BRIDGE_PORT"])), Handler).serve_forever()
PYEOF

fuser -k "${BRIDGE_PORT}/tcp" 2>/dev/null || true
ZAI_API_KEY="$ZAI_API_KEY" ZAI_MODEL="$ZAI_MODEL" BRIDGE_PORT="$BRIDGE_PORT" python3 "$BRIDGE_SCRIPT" &
BRIDGE_PID=$!
trap "kill $BRIDGE_PID 2>/dev/null || true" EXIT
sleep 1

unset ANTHROPIC_API_KEY
export ANTHROPIC_BASE_URL="http://127.0.0.1:$BRIDGE_PORT"
export ANTHROPIC_AUTH_TOKEN="$ZAI_API_KEY"
export ANTHROPIC_DEFAULT_OPUS_MODEL="$ZAI_MODEL"
export ANTHROPIC_DEFAULT_SONNET_MODEL="$ZAI_MODEL"
export ANTHROPIC_DEFAULT_HAIKU_MODEL="$ZAI_MODEL"
node "$CLAUDE_JS"
