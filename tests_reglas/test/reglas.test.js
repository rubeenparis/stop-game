// Tests de las reglas de Firestore. Correos ficticios.
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import {
  initializeTestEnvironment, assertSucceeds, assertFails,
} from '@firebase/rules-unit-testing';
import {
  doc, getDoc, setDoc, updateDoc, deleteDoc, writeBatch, serverTimestamp, Timestamp,
} from 'firebase/firestore';
import { beforeAll, afterAll, beforeEach, describe, it } from 'vitest';

const A = 'uidA', B = 'uidB', X = 'uidX';
const correos = { [A]: 'a@test.invalid', [B]: 'b@test.invalid', [X]: 'x@test.invalid' };
let env;

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-stop',
    firestore: { rules: readFileSync(resolve('..', 'firestore.rules'), 'utf8') },
  });
});
afterAll(() => env?.cleanup());
beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'config/acceso'), {
      emails: [correos[A], correos[B].toUpperCase().toLowerCase()],
    });
  });
});

const db = (uid, verificado = true, proveedor = 'google.com') =>
  env.authenticatedContext(uid, {
    email: correos[uid], email_verified: verificado,
    firebase: { sign_in_provider: proveedor, identities: {} },
  }).firestore();
const partidaRef = (f) => doc(f, 'partidas/actual');
const rondaRef = (f, n) => doc(f, `partidas/actual/rondas/${n}`);
const respRef = (f, n, uid) => doc(f, `partidas/actual/rondas/${n}/respuestas/${uid}`);

const partidaNueva = (uid, extra = {}) => ({
  estado: 'creada', creador: uid, jugadores: [uid], numRondas: 2,
  categorias: ['País', 'Fruta'], listos: {}, rondaActual: 0, estadoRonda: null,
  letrasUsadas: [], marcador: {}, salidos: {}, canceladaPor: null,
  creadaEn: serverTimestamp(), ...extra,
});

async function sembrar(datos) {
  await env.withSecurityRulesDisabled(async (ctx) => {
    for (const [ruta, valor] of Object.entries(datos)) {
      await setDoc(doc(ctx.firestore(), ruta), valor);
    }
  });
}

const base = {
  estado: 'categorias', creador: A, jugadores: [A, B], numRondas: 2,
  categorias: ['País', 'Fruta'], listos: {}, rondaActual: 0, estadoRonda: null,
  letrasUsadas: [], marcador: {}, salidos: {}, canceladaPor: null,
};

// Empieza la ronda n como lo haría el cliente (D-031).
function batchEmpezar(f, partida, letra) {
  const n = partida.rondaActual + 1;
  const b = writeBatch(f);
  b.set(rondaRef(f, n), {
    numero: n, letra, estado: 'jugando', inicio: serverTimestamp(),
    paradaPor: null, paradaEn: null, igual: ['no', 'no'],
    invalidas: { [A]: [false, false], [B]: [false, false] }, confirmados: {}, puntos: null,
  });
  b.update(partidaRef(f), {
    rondaActual: n, estadoRonda: 'jugando', estado: 'en_curso', listos: {},
    letrasUsadas: [...partida.letrasUsadas, letra],
  });
  return b;
}

const enJuego = { ...base, estado: 'en_curso', rondaActual: 1, estadoRonda: 'jugando', letrasUsadas: ['M'] };
const rondaJugando = {
  numero: 1, letra: 'M', estado: 'jugando', paradaPor: null, paradaEn: null,
  igual: ['no', 'no'], invalidas: { [A]: [false, false], [B]: [false, false] },
  confirmados: {}, puntos: null,
};

function batchParar(f, uid, igual = ['no', 'no']) {
  const b = writeBatch(f);
  b.update(rondaRef(f, 1), { estado: 'revision', paradaPor: uid, paradaEn: serverTimestamp(), igual });
  b.update(partidaRef(f), { estadoRonda: 'revision' });
  return b;
}

describe('T-020 autorización, jugadores y compartido', () => {
  it('anónimo, no listado y no verificado: denegados', async () => {
    await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), 'config/acceso')));
    await assertFails(getDoc(doc(db(X), 'config/acceso')));
    await assertFails(getDoc(doc(db(A, false), 'config/acceso')));
    await assertSucceeds(getDoc(doc(db(A), 'config/acceso')));
  });
  it('correo de la lista con otro proveedor que no es Google: denegado', async () => {
    await assertFails(getDoc(doc(db(A, true, 'password'), 'config/acceso')));
    await assertFails(getDoc(doc(db(A, true, 'custom'), 'config/acceso')));
  });
  it('quien no está en la lista no lee ni escribe nada', async () => {
    const rutas = ['config/acceso', 'compartido/ultimasCategorias', `jugadores/${A}`, `jugadores/${X}`,
      'partidas/actual', 'partidas/actual/rondas/1', `partidas/actual/rondas/1/respuestas/${A}`, 'otra/cosa'];
    await sembrar({
      'compartido/ultimasCategorias': { categorias: ['País'] }, [`jugadores/${A}`]: { apodo: 'Ana' },
      'partidas/actual': enJuego, 'partidas/actual/rondas/1': rondaJugando,
      [`partidas/actual/rondas/1/respuestas/${A}`]: { valores: ['m', 'n'] },
    });
    for (const f of [db(X), env.unauthenticatedContext().firestore()]) {
      for (const r of rutas) {
        await assertFails(getDoc(doc(f, r)));
        await assertFails(setDoc(doc(f, r), { apodo: 'Intruso' }));
        await assertFails(deleteDoc(doc(f, r)));
      }
    }
  });
  it('nadie escribe config/acceso', async () => {
    await assertFails(setDoc(doc(db(A), 'config/acceso'), { emails: [] }));
  });
  it('apodo: propio sí, ajeno no, límites y campos extra', async () => {
    await assertSucceeds(setDoc(doc(db(A), `jugadores/${A}`), { apodo: 'Ana' }));
    await assertFails(setDoc(doc(db(A), `jugadores/${B}`), { apodo: 'Otro' }));
    await assertFails(setDoc(doc(db(A), `jugadores/${A}`), { apodo: '   ' }));
    await assertFails(setDoc(doc(db(A), `jugadores/${A}`), { apodo: 'a'.repeat(21) }));
    await assertFails(setDoc(doc(db(A), `jugadores/${A}`), { apodo: 'x', correo: 'y' }));
    await assertFails(setDoc(doc(db(X), `jugadores/${X}`), { apodo: 'Intruso' }));
  });
  it('últimas categorías', async () => {
    await assertSucceeds(setDoc(doc(db(A), 'compartido/ultimasCategorias'), { categorias: ['País'] }));
    await assertFails(setDoc(doc(db(A), 'compartido/ultimasCategorias'), { categorias: Array(13).fill('x') }));
    await assertFails(setDoc(doc(db(A), 'compartido/ultimasCategorias'), { categorias: ['a'.repeat(25)] }));
  });
});

describe('T-021 partida', () => {
  it('crear: válida, rondas fuera de rango, ya existente, otro creador', async () => {
    await assertFails(setDoc(partidaRef(db(A)), partidaNueva(A, { numRondas: 0 })));
    await assertFails(setDoc(partidaRef(db(A)), partidaNueva(A, { numRondas: 23 })));
    await assertFails(setDoc(partidaRef(db(A)), partidaNueva(B)));
    await assertFails(setDoc(partidaRef(db(X)), partidaNueva(X)));
    await assertSucceeds(setDoc(partidaRef(db(A)), partidaNueva(A)));
    await assertFails(setDoc(partidaRef(db(B)), partidaNueva(B)));
  });
  it('unirse: el otro sí; el creador o un tercero no', async () => {
    await sembrar({ 'partidas/actual': { ...base, estado: 'creada', jugadores: [A] } });
    await assertFails(updateDoc(partidaRef(db(A)), { jugadores: [A, A], estado: 'categorias' }));
    await assertFails(updateDoc(partidaRef(db(X)), { jugadores: [A, X], estado: 'categorias' }));
    await assertSucceeds(updateDoc(partidaRef(db(B)), { jugadores: [A, B], estado: 'categorias' }));
    await assertFails(updateDoc(partidaRef(db(B)), { jugadores: [A, B], estado: 'categorias' }));
  });
  it('categorías: vaciar listos obligatorio y límites', async () => {
    await sembrar({ 'partidas/actual': { ...base, listos: { [A]: true } } });
    await assertFails(updateDoc(partidaRef(db(B)), { categorias: ['X'] }));
    await assertFails(updateDoc(partidaRef(db(B)), { categorias: Array(13).fill('x'), listos: {} }));
    await assertFails(updateDoc(partidaRef(db(B)), { categorias: ['a'.repeat(25)], listos: {} }));
    await assertFails(updateDoc(partidaRef(db(B)), { categorias: ['  '], listos: {} }));
    await assertSucceeds(updateDoc(partidaRef(db(B)), { categorias: ['País', 'País'], listos: {} }));
  });
  it('listo: solo el propio', async () => {
    await sembrar({ 'partidas/actual': base });
    await assertFails(updateDoc(partidaRef(db(A)), { listos: { [B]: true } }));
    await assertSucceeds(updateDoc(partidaRef(db(A)), { listos: { [A]: true } }));
    await assertSucceeds(updateDoc(partidaRef(db(A)), { listos: { [A]: false } }));
  });
  it('cancelar y salir; no desde terminada; borrar solo acabada', async () => {
    await sembrar({ 'partidas/actual': enJuego });
    await assertFails(deleteDoc(partidaRef(db(A))));
    await assertSucceeds(updateDoc(partidaRef(db(A)), { estado: 'cancelada', canceladaPor: A, salidos: { [A]: true } }));
    await assertFails(updateDoc(partidaRef(db(B)), { salidos: { [A]: true, [B]: false } }));
    await assertSucceeds(updateDoc(partidaRef(db(B)), { salidos: { [A]: true, [B]: true } }));
    await assertSucceeds(deleteDoc(partidaRef(db(B))));

    await sembrar({ 'partidas/actual': { ...enJuego, estado: 'terminada' } });
    await assertFails(updateDoc(partidaRef(db(A)), { estado: 'cancelada', canceladaPor: A, salidos: { [A]: true } }));
  });
  it('borrar una creada sin rival: solo el creador', async () => {
    await sembrar({ 'partidas/actual': { ...base, estado: 'creada', jugadores: [A] } });
    await assertFails(deleteDoc(partidaRef(db(B))));
    await assertSucceeds(deleteDoc(partidaRef(db(A))));
  });
});

describe('T-022 rondas y respuestas', () => {
  it('empezar ronda: flujo feliz y letras inválidas', async () => {
    const p = { ...base, listos: { [B]: true } };
    await sembrar({ 'partidas/actual': p });
    await assertFails(batchEmpezar(db(A), p, 'Ñ').commit());
    await assertFails(batchEmpezar(db(A), p, 'K').commit());
    await assertSucceeds(batchEmpezar(db(A), p, 'M').commit());
  });
  it('empezar ronda: sin el Listo del rival, letra usada o más rondas de la cuenta', async () => {
    await sembrar({ 'partidas/actual': base });
    await assertFails(batchEmpezar(db(A), base, 'M').commit());
    const p = { ...base, estado: 'en_curso', estadoRonda: 'cerrada', rondaActual: 1, letrasUsadas: ['M'], listos: { [B]: true } };
    await sembrar({ 'partidas/actual': p });
    await assertFails(batchEmpezar(db(A), p, 'M').commit());
    const llena = { ...p, rondaActual: 2, letrasUsadas: ['M', 'P'] };
    await sembrar({ 'partidas/actual': llena });
    await assertFails(batchEmpezar(db(A), llena, 'S').commit());
  });
  it('respuestas: propias sí; del rival, tamaño o longitud no', async () => {
    await sembrar({ 'partidas/actual': enJuego, 'partidas/actual/rondas/1': rondaJugando });
    await assertSucceeds(setDoc(respRef(db(A), 1, A), { valores: ['Malta', ''] }));
    await assertFails(setDoc(respRef(db(A), 1, B), { valores: ['x', 'y'] }));
    await assertFails(setDoc(respRef(db(A), 1, A), { valores: ['x'] }));
    await assertFails(setDoc(respRef(db(A), 1, A), { valores: ['a'.repeat(41), 'y'] }));
    await assertFails(setDoc(respRef(db(A), 1, A), { valores: ['x', 'y'], extra: 1 }));
    await assertFails(setDoc(respRef(db(X), 1, X), { valores: ['x', 'y'] }));
  });
  it('STOP: con vacías no; ajeno no; flujo feliz; respuesta tardía rechazada', async () => {
    await sembrar({ 'partidas/actual': enJuego, 'partidas/actual/rondas/1': rondaJugando });
    await setDoc(respRef(db(A), 1, A), { valores: ['Malta', ''] });
    await assertFails(batchParar(db(A), A).commit());
    await setDoc(respRef(db(A), 1, A), { valores: ['Malta', 'Mango'] });
    await assertFails(batchParar(db(A), B).commit());
    await assertSucceeds(batchParar(db(A), A, ['no', 'sugerido']).commit());
    // REQ-057 estricto
    await assertFails(setDoc(respRef(db(B), 1, B), { valores: ['Mali', 'Mora'] }));
    // segundo STOP no tiene efecto
    await assertFails(batchParar(db(B), B).commit());
  });
  it('STOP con vacías: solo pasados 10 segundos', async () => {
    for (const [segundos, permitido] of [[5, false], [11, true]]) {
      await sembrar({
        'partidas/actual': enJuego,
        'partidas/actual/rondas/1': { ...rondaJugando, inicio: Timestamp.fromMillis(Date.now() - segundos * 1000) },
        [`partidas/actual/rondas/1/respuestas/${A}`]: { valores: ['Malta', ''] },
      });
      await (permitido ? assertSucceeds : assertFails)(batchParar(db(A), A).commit());
    }
  });
  it('revisión: marcar exige vaciar confirmados; volver a jugando no', async () => {
    const revision = { ...rondaJugando, estado: 'revision', paradaPor: A, confirmados: { [A]: true } };
    await sembrar({ 'partidas/actual': { ...enJuego, estadoRonda: 'revision' }, 'partidas/actual/rondas/1': revision });
    await assertFails(updateDoc(rondaRef(db(B), 1), { igual: ['aceptado', 'no'] }));
    await assertSucceeds(updateDoc(rondaRef(db(B), 1), { igual: ['aceptado', 'no'], confirmados: {} }));
    await assertFails(updateDoc(rondaRef(db(B), 1), { estado: 'jugando' }));
    await assertFails(updateDoc(rondaRef(db(B), 1), { igual: ['raro', 'no'], confirmados: {} }));
  });
  it('confirmar y cerrar: solo tras la confirmación del rival', async () => {
    const revision = { ...rondaJugando, estado: 'revision', paradaPor: A };
    await sembrar({ 'partidas/actual': { ...enJuego, estadoRonda: 'revision' }, 'partidas/actual/rondas/1': revision });
    const cierre = (f) => {
      const b = writeBatch(f);
      b.update(rondaRef(f, 1), { estado: 'cerrada', confirmados: { [A]: true, [B]: true }, puntos: { [A]: [10, 5], [B]: [0, 5] } });
      b.update(partidaRef(f), { estadoRonda: 'cerrada', marcador: { [A]: 15, [B]: 5 } });
      return b;
    };
    await assertFails(cierre(db(B)).commit());
    await assertFails(updateDoc(rondaRef(db(A), 1), { confirmados: { [B]: true } }));
    await assertSucceeds(updateDoc(rondaRef(db(A), 1), { confirmados: { [A]: true } }));
    await assertSucceeds(cierre(db(B)).commit());
  });
  it('cerrar la última ronda obliga a terminar la partida', async () => {
    const p = { ...enJuego, rondaActual: 2, numRondas: 2, letrasUsadas: ['M', 'P'], estadoRonda: 'revision' };
    const revision = { ...rondaJugando, numero: 2, letra: 'P', estado: 'revision', paradaPor: A, confirmados: { [A]: true } };
    await sembrar({ 'partidas/actual': p, 'partidas/actual/rondas/2': revision });
    const cierre = (f, estado) => {
      const b = writeBatch(f);
      b.update(rondaRef(f, 2), { estado: 'cerrada', confirmados: { [A]: true, [B]: true }, puntos: { [A]: [10, 10], [B]: [10, 10] } });
      b.update(partidaRef(f), { estadoRonda: 'cerrada', marcador: { [A]: 20, [B]: 20 }, estado });
      return b;
    };
    await assertFails(cierre(db(B), 'en_curso').commit());
    await assertSucceeds(cierre(db(B), 'terminada').commit());
  });
  it('borrado: solo con la partida acabada', async () => {
    await sembrar({
      'partidas/actual': enJuego, 'partidas/actual/rondas/1': rondaJugando,
      [`partidas/actual/rondas/1/respuestas/${A}`]: { valores: ['a', 'b'] },
    });
    await assertFails(deleteDoc(rondaRef(db(A), 1)));
    await sembrar({ 'partidas/actual': { ...enJuego, estado: 'terminada' } });
    const f = db(A);
    const b = writeBatch(f);
    b.delete(respRef(f, 1, A));
    b.delete(rondaRef(f, 1));
    b.delete(partidaRef(f));
    await assertSucceeds(b.commit());
  });
});
