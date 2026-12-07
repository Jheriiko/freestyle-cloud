import makeWASocket, { useMultiFileAuthState, DisconnectReason, fetchLatestBaileysVersion } from '@whiskeysockets/baileys'
import pino from 'pino'
import fs from 'fs'

const PROV = (process.env.PROVEEDOR || 'gemini').toLowerCase()
const KEY = process.env.API_KEY || process.env.GEMINI_KEY
const NUMERO = process.env.NUMERO
const MODELO = process.env.MODELO || (PROV === 'gemini' ? 'gemini-3.5-flash-lite' : '')
const URL_BASE = (process.env.URL_BASE || 'https://api.openai.com/v1').replace(/\/$/, '')
const MAX = 20
const ARCHIVO = new URL('./chats.json', import.meta.url)
const PERSONA = new URL('./personalidad.txt', import.meta.url)

if (!KEY || !MODELO) { console.log('Falta API_KEY o MODELO en ~/botwa/.env'); process.exit(100) }

let historial = {}
try { historial = JSON.parse(fs.readFileSync(ARCHIVO, 'utf8')) } catch {}
const guardar = () => fs.writeFileSync(ARCHIVO, JSON.stringify(historial))

async function llamar(sistema, h) {
  if (PROV === 'gemini') {
    const r = await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${MODELO}:generateContent`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'x-goog-api-key': KEY },
      body: JSON.stringify({
        system_instruction: { parts: [{ text: sistema }] },
        contents: h.map(x => ({ role: x.role === 'assistant' ? 'model' : 'user', parts: [{ text: x.text }] }))
      })
    })
    const j = await r.json()
    return { texto: j.candidates?.[0]?.content?.parts?.[0]?.text, raw: j }
  }
  if (PROV === 'anthropic') {
    const r = await fetch('https://api.anthropic.com/v1/messages', {
      method: 'POST',
      headers: { 'content-type': 'application/json', 'x-api-key': KEY, 'anthropic-version': '2023-06-01' },
      body: JSON.stringify({ model: MODELO, max_tokens: 500, system: sistema, messages: h.map(x => ({ role: x.role, content: x.text })) })
    })
    const j = await r.json()
    return { texto: j.content?.[0]?.text, raw: j }
  }
  const r = await fetch(`${URL_BASE}/chat/completions`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${KEY}` },
    body: JSON.stringify({ model: MODELO, messages: [{ role: 'system', content: sistema }, ...h.map(x => ({ role: x.role, content: x.text }))] })
  })
  const j = await r.json()
  return { texto: j.choices?.[0]?.message?.content, raw: j }
}

async function preguntar(chat, texto) {
  const sistema = fs.readFileSync(PERSONA, 'utf8')
  const h = historial[chat] ?? []
  h.push({ role: 'user', text: texto })
  let res
  try { res = await llamar(sistema, h) } catch (e) { res = { raw: e.message } }
  if (!res.texto) {
    console.log('Error IA:', JSON.stringify(res.raw).slice(0, 300))
    h.pop()
    return 'Ahora no puedo responder.'
  }
  h.push({ role: 'assistant', text: res.texto })
  const rec = h.slice(-MAX)
  while (rec[0]?.role === 'assistant') rec.shift()
  historial[chat] = rec
  guardar()
  return res.texto
}

async function iniciar() {
  const { state, saveCreds } = await useMultiFileAuthState('sesion')
  let version
  try { ({ version } = await fetchLatestBaileysVersion()) } catch {}
  const sock = makeWASocket({ auth: state, version, browser: ['Ubuntu', 'Chrome', '22.04.4'], logger: pino({ level: 'silent' }) })

  let pedido = false
  sock.ev.on('creds.update', saveCreds)
  sock.ev.on('connection.update', async ({ connection, lastDisconnect, qr }) => {
    if (qr && !sock.authState.creds.registered && !pedido) {
      pedido = true
      try { console.log('Código:', await sock.requestPairingCode(NUMERO)) }
      catch (e) { console.log('Error pidiendo código:', e.message) }
    }
    if (connection === 'open') console.log('Conectado con', PROV, MODELO)
    if (connection === 'close') {
      const c = lastDisconnect?.error?.output?.statusCode
      console.log('Cerrada, código', c)
      if (c === DisconnectReason.loggedOut || c === 401) { console.log('SESION CERRADA: hay que vincular de nuevo'); process.exit(100) }
      setTimeout(iniciar, 3000)
    }
  })

  sock.ev.on('messages.upsert', async ({ messages }) => {
    const m = messages[0]
    if (!m.message || m.key.fromMe || m.key.remoteJid.endsWith('@g.us')) return
    const texto = m.message.conversation || m.message.extendedTextMessage?.text
    if (!texto) return
    const j = m.key.remoteJid
    console.log('MSG', j.split('@')[0], ':', texto)
    try {
      if (texto.trim().toLowerCase() === '/reset') {
        delete historial[j]; guardar()
        await sock.sendMessage(j, { text: 'listo empezamos de cero 🤭' })
        return
      }
      await sock.readMessages([m.key])
      await sock.sendPresenceUpdate('composing', j)
      const [r] = await Promise.all([preguntar(j, texto), new Promise(x => setTimeout(x, 3000 + Math.random() * 4000))])
      await sock.sendPresenceUpdate('paused', j)
      console.log('RESP:', r)
      await sock.sendMessage(j, { text: r })
    } catch (e) { console.log('Error:', e.message) }
  })
}
iniciar()
