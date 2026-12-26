// Flujo válido completo con el máximo de categorías (12) y textos de longitud
// máxima: comprueba que las reglas no superan el límite de 1000 expresiones.
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { initializeTestEnvironment, assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import { doc, setDoc, updateDoc, deleteDoc, writeBatch, serverTimestamp, runTransaction, arrayUnion, deleteField } from 'firebase/firestore';
import { beforeAll, afterAll, beforeEach, describe, it } from 'vitest';

const A = 'uidA', B = 'uidB';
let env, a, b;
beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-stop-limites',
    firestore: { rules: readFileSync(resolve('..', 'firestore.rules'), 'utf8') },
  });
});
afterAll(() => env?.cleanup());
beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled((c) =>
    setDoc(doc(c.firestore(), 'config/acceso'), { emails: ['a@test.invalid', 'b@test.invalid'] }));
  a = env.authenticatedContext(A, { email: 'a@test.invalid', email_verified: true, firebase: { sign_in_provider: 'google.com', identities: {} } }).firestore();
  b = env.authenticatedContext(B, { email: 'b@test.invalid', email_verified: true, firebase: { sign_in_provider: 'google.com', identities: {} } }).firestore();
});

const P = (f) => doc(f, 'salas/BCDF');
const R = (f, n = 1) => doc(f, `salas/BCDF/rondas/${n}`);
const V = (f, u, n = 1) => doc(f, `salas/BCDF/rondas/${n}/respuestas/${u}`);
const rep = (c, v) => Array(c).fill(v);
const crear = (cats) => ({
  estado: 'creada', creador: A, jugadores: [A], numRondas: 1, categorias: cats, listos: {},
  rondaActual: 0, estadoRonda: null, letrasUsadas: [], marcador: {}, salidos: {},
  canceladaPor: null, creadaEn: serverTimestamp(),
});
async function hastaJugando(c) {
  const cats = rep(c, 'c'.repeat(24));
  await assertSucceeds(setDoc(P(a), crear([])));
  await assertSucceeds(updateDoc(P(b), { jugadores: [A, B], estado: 'categorias', categorias: cats }));
  await assertSucceeds(updateDoc(P(a), { categorias: [...cats].fill('d'.repeat(24)), listos: {} }));
  await assertSucceeds(updateDoc(P(a), { [`listos.${A}`]: true }));
  await assertSucceeds(updateDoc(P(a), { [`listos.${A}`]: false }));
  await assertSucceeds(updateDoc(P(a), { [`listos.${A}`]: true }));
  const l = writeBatch(b);
  l.set(R(b), {
    numero: 1, letra: 'M', estado: 'jugando', inicio: serverTimestamp(), paradaPor: null,
    paradaEn: null, igual: rep(c, 'no'), invalidas: { [A]: rep(c, false), [B]: rep(c, false) },
    confirmados: {}, puntos: null,
  });
  l.update(P(b), { rondaActual: 1, estadoRonda: 'jugando', estado: 'en_curso', listos: {}, letrasUsadas: ['M'] });
  l.set(doc(b, `parejas/${A}_${B}`), { categorias: cats });
  await assertSucceeds(l.commit());
}

describe.each([1, 8, 12])('flujo completo con %i categorías', (c) => {
  it('de crear a borrar, con transacciones como la app', async () => {
    await hastaJugando(c);
    await assertSucceeds(setDoc(V(a, A), { valores: rep(c, 'x'.repeat(40)) }));
    await assertSucceeds(setDoc(V(b, B), { valores: rep(c, 'y'.repeat(40)) }));
    await assertSucceeds(runTransaction(a, async (t) => {
      await t.get(R(a)); await t.get(P(a)); await t.get(V(a, A)); await t.get(V(a, B));
      t.update(R(a), { estado: 'revision', paradaPor: A, paradaEn: serverTimestamp(), igual: rep(c, 'sugerido') });
      t.update(P(a), { estadoRonda: 'revision' });
    }));
    await assertSucceeds(updateDoc(R(b), {
      igual: rep(c, 'descartado'), invalidas: { [A]: rep(c, true), [B]: rep(c, false) }, confirmados: {},
    }));
    for (const [f, de] of [[a, A], [b, B]]) {
      await assertSucceeds(updateDoc(R(f), { chat: arrayUnion({ de, texto: 'x'.repeat(200), en: 1 }) }));
    }
    await assertSucceeds(updateDoc(R(a), { [`confirmados.${A}`]: true }));
    await assertSucceeds(runTransaction(b, async (t) => {
      await t.get(R(b)); await t.get(P(b));
      t.update(R(b), { estado: 'cerrada', confirmados: { [A]: true, [B]: true }, puntos: { [A]: rep(c, 0), [B]: rep(c, 10) }, chat: deleteField() });
      t.update(P(b), { estadoRonda: 'cerrada', marcador: { [A]: 0, [B]: 10 * c }, estado: 'terminada' });
    }));
    await assertSucceeds(updateDoc(P(a), { [`salidos.${A}`]: true }));
    await assertSucceeds(updateDoc(P(b), { [`salidos.${B}`]: true }));
    const l = writeBatch(b);
    [V(b, A), V(b, B), R(b), P(b)].forEach((r) => l.delete(r));
    await assertSucceeds(l.commit());
  });
  it('cancelar en curso y STOP con una vacía', async () => {
    await hastaJugando(c);
    await assertSucceeds(setDoc(V(a, A), { valores: [...rep(c - 1, 'x'), ' '] }));
    const l = writeBatch(a);
    l.update(R(a), { estado: 'revision', paradaPor: A, paradaEn: serverTimestamp(), igual: rep(c, 'no') });
    l.update(P(a), { estadoRonda: 'revision' });
    await assertFails(l.commit());
    await assertSucceeds(updateDoc(P(a), { estado: 'cancelada', canceladaPor: A, salidos: { [A]: true } }));
  });
});

it('borrar en un solo lote una partida de 22 rondas', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const f = ctx.firestore();
    await setDoc(P(f), { ...crear(['x']), estado: 'terminada', jugadores: [A, B], rondaActual: 22, numRondas: 22 });
    for (let n = 1; n <= 22; n++) {
      await setDoc(R(f, n), { numero: n });
      await setDoc(V(f, A, n), { valores: ['x'] });
      await setDoc(V(f, B, n), { valores: ['x'] });
    }
  });
  const l = writeBatch(a);
  for (let n = 1; n <= 22; n++) [V(a, A, n), V(a, B, n), R(a, n)].forEach((r) => l.delete(r));
  l.delete(P(a));
  await assertSucceeds(l.commit());
});
