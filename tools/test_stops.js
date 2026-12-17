// Runs tools/test_stops.lua in the fengari Lua VM (npm install in tools/ first).
// Usage (repo root): node tools/test_stops.js [path/to/stops.script.lua]
const path = require('path');
const fs = require('fs');
const { lua, lauxlib, lualib, to_luastring } = require('fengari');

const script = process.argv[2] ||
  path.join(__dirname, '..', 'luca_tram_stops_1', 'content', 'stations', 'luca_tram_stops', 'stops.script.lua');
const L = lauxlib.luaL_newstate();
lualib.luaL_openlibs(L);
const code = fs.readFileSync(path.join(__dirname, 'test_stops.lua'));
if (lauxlib.luaL_loadbuffer(L, code, null, to_luastring('test_stops.lua')) !== lua.LUA_OK) {
  console.error(lua.lua_tojsstring(L, -1)); process.exit(2);
}
lua.lua_pushstring(L, to_luastring(script));
if (lua.lua_pcall(L, 1, 0, 0) !== lua.LUA_OK) {
  console.error('Lua error: ' + lua.lua_tojsstring(L, -1)); process.exit(1);
}
