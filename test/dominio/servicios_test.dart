import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stop/estado/conexion.dart';
import 'package:stop/estado/guardador_respuestas.dart';

void main() {
  group('T-034 EvaluadorConexion', () {
    test('sin red: sin conexión al momento', () {
      final cambios = <bool>[];
      final e = EvaluadorConexion(alCambiar: cambios.add);
      e.red(false);
      expect(cambios, [false]);
      e.red(true);
      expect(cambios, [false, true]);
    });
    test('solo caché más de 3 s: sin conexión; vuelve con datos del servidor',
        () {
      fakeAsync((async) {
        final cambios = <bool>[];
        final e = EvaluadorConexion(alCambiar: cambios.add);
        e.desdeCache(true);
        async.elapse(const Duration(seconds: 2));
        expect(cambios, isEmpty);
        async.elapse(const Duration(seconds: 2));
        expect(cambios, [false]);
        e.desdeCache(false);
        expect(cambios, [false, true]);
      });
    });
    test('caché breve no cambia nada', () {
      fakeAsync((async) {
        final cambios = <bool>[];
        final e = EvaluadorConexion(alCambiar: cambios.add);
        e.desdeCache(true);
        async.elapse(const Duration(seconds: 1));
        e.desdeCache(false);
        async.elapse(const Duration(seconds: 5));
        expect(cambios, isEmpty);
      });
    });
  });

  group('D-032 GuardadorRespuestas', () {
    test('debounce: un solo envío tras dejar de escribir', () {
      fakeAsync((async) {
        final envios = <List<String>>[];
        final g = GuardadorRespuestas(
          iniciales: ['', ''],
          enviar: (v) async => envios.add(v),
        );
        g.cambiar(0, 'M');
        async.elapse(const Duration(milliseconds: 300));
        g.cambiar(0, 'Ma');
        async.elapse(const Duration(milliseconds: 300));
        expect(envios, isEmpty);
        async.elapse(const Duration(milliseconds: 300));
        expect(envios, [
          ['Ma', '']
        ]);
      });
    });
    test('vaciarYa envía lo pendiente; descartar lo olvida', () {
      fakeAsync((async) {
        final envios = <List<String>>[];
        final g = GuardadorRespuestas(
          iniciales: [''],
          enviar: (v) async => envios.add(v),
        );
        g.cambiar(0, 'Malta');
        g.vaciarYa();
        expect(envios.length, 1);
        g.cambiar(0, 'Malí');
        g.descartar();
        async.elapse(const Duration(seconds: 2));
        expect(envios.length, 1);
        g.cambiar(0, 'otra');
        expect(g.valores, ['Malí']);
      });
    });
  });
}
