export default [{
  files: ["**/*.js"],
  languageOptions: { ecmaVersion: "latest", sourceType: "script", globals: Object.fromEntries(
    ["window","document","localStorage","requestAnimationFrame","setTimeout","setInterval",
     "clearInterval","clearTimeout","console","Math","Date","JSON","Image","Audio","navigator",
     "performance"].map(n => [n, "readonly"])) },
  rules: { "no-undef": "error", "no-unused-vars": "warn", "no-dupe-keys": "error", "no-unreachable": "warn" }
}];
