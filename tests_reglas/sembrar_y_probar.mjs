// T-050: ejecuta test/emulador/partida_test.dart (dos jugadores) en Chrome
// contra los emuladores. `flutter test --platform chrome` se cuelga con
// Flutter 3.29 y Chrome 158, así que se compila como página en una copia
// temporal (build/prueba_web) y se leen los resultados de la consola.
import { spawn, spawnSync } from 'node:child_process';
import { cpSync, existsSync, mkdirSync, mkdtempSync, readFileSync, writeFileSync } from 'node:fs';
import { createServer } from 'node:http';
import { tmpdir } from 'node:os';
import { extname, join, normalize, resolve } from 'node:path';

const raiz = resolve('..');
const copia = join(raiz, 'build', 'prueba_web');
const LIMITE_MS = 90_000;

function flutter(orden) {
  const r = spawnSync(`flutter ${orden}`, { cwd: copia, shell: true, encoding: 'utf8' });
  if (r.status !== 0) {
    console.error(r.stdout, r.stderr);
    process.exit(1);
  }
}

async function sembrar() {
  const r = await fetch(
    'http://127.0.0.1:8080/v1/projects/demo-stop/databases/(default)/documents/config/acceso',
    {
      method: 'PATCH',
      headers: { Authorization: 'Bearer owner', 'Content-Type': 'application/json' },
      body: JSON.stringify({ fields: { emails: { arrayValue: { values: [
        { stringValue: 'a@test.invalid' }, { stringValue: 'b@test.invalid' }] } } } }),
    });
  if (!r.ok) throw new Error(`No se pudo sembrar: ${r.status}`);
}

// SIN_COMPILAR=1 repite las pruebas con la última compilación.
if (!process.env.SIN_COMPILAR) {
  mkdirSync(join(copia, 'web'), { recursive: true });
  for (const f of ['pubspec.yaml', 'pubspec.lock', 'lib']) {
    cpSync(join(raiz, f), join(copia, f), { recursive: true });
  }
  cpSync(join(raiz, 'test', 'emulador', 'partida_test.dart'), join(copia, 'lib', 'prueba.dart'));
  writeFileSync(join(copia, 'web', 'index.html'),
    '<!DOCTYPE html><html><head><base href="$FLUTTER_BASE_HREF"></head>' +
    '<body><script src="flutter_bootstrap.js" async></script></body></html>');
  flutter('pub get --offline');
  flutter('build web --profile --no-pub --no-web-resources-cdn -t lib/prueba.dart');
}
await sembrar();

const sitio = join(copia, 'build', 'web');
const tipos = { '.html': 'text/html', '.js': 'text/javascript', '.json': 'application/json', '.wasm': 'application/wasm' };
const servidor = createServer((q, s) => {
  const ruta = normalize(decodeURIComponent(new URL(q.url, 'http://x').pathname));
  const f = join(sitio, ruta === '\\' || ruta === '/' ? 'index.html' : ruta);
  if (!f.startsWith(sitio) || !existsSync(f)) return s.writeHead(404).end();
  s.writeHead(200, { 'Content-Type': tipos[extname(f)] ?? 'application/octet-stream' }).end(readFileSync(f));
}).listen(0, '127.0.0.1');
await new Promise((ok) => servidor.once('listening', ok));

const chrome = process.env.CHROME_PATH ?? 'C:/Program Files/Google/Chrome/Application/chrome.exe';
const proceso = spawn(chrome, [
  '--headless=new', '--disable-gpu', '--no-first-run', '--enable-logging=stderr',
  `--user-data-dir=${mkdtempSync(join(tmpdir(), 'stop-chrome-'))}`,
  `http://127.0.0.1:${servidor.address().port}/`,
]);
let fin;
const terminado = new Promise((ok) => { fin = ok; });
let resto = '';
proceso.stderr.on('data', (d) => {
  const lineas = (resto + d).split(/\r?\n/);
  resto = lineas.pop();
  for (const l of lineas) {
    if (!l.includes('CONSOLE')) continue;
    console.log(l.replace(/^.*?CONSOLE[^\]]*\] ?/, ''));
    if (l.includes('All tests passed!')) fin(0);
    if (l.includes('Some tests failed')) fin(1);
  }
});
proceso.on('exit', () => fin(1));
setTimeout(() => { console.error('Tiempo agotado'); fin(1); }, LIMITE_MS);
const codigo = await terminado;
proceso.kill();
servidor.close();
process.exit(codigo);
