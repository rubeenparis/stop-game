# Stop!

Juego "Stop" (Basta, Tutti Frutti) en tiempo real y por parejas: cada una juega
en su sala privada, a la que se entra con un código.
Android + Flutter + Firebase (plan Spark, sin Cloud Functions).

> **Proyecto privado.** El código se publica solo como muestra. No se distribuyen
> APK y no se puede jugar con él: el acceso está limitado, en el servidor, a una
> lista cerrada de cuentas. La configuración de Firebase y la clave de firma no
> están en el repositorio.
>
> No se concede ninguna licencia de uso, copia, modificación ni distribución.
> Todos los derechos reservados.

## Requisitos del entorno

- Flutter estable (probado con 3.29.0 / Dart 3.7.0).
- JDK 17 o superior (`JAVA_HOME` apuntando a él), necesario para Gradle y para el emulador de Firestore.
- Node.js LTS y Firebase CLI (`npm install -g firebase-tools`).

## Configuración de Firebase

`android/app/google-services.json` **no se versiona**.
Descárgalo de la consola de Firebase (Configuración del proyecto → Tus apps) y
cópialo en `android/app/`.
Sin él, la app compila pero no puede conectarse a Firebase.

## Tests

```powershell
flutter analyze
flutter test
```

Tests de las reglas de Firestore contra el emulador (descarga el emulador la primera vez):

```powershell
cd tests_reglas
npm install
npm test
```

Partida automática entre dos jugadores (necesita Chrome; usa el código real de la app y las reglas, contra los emuladores):

```powershell
cd tests_reglas
npm run test:app
```

## Ejecutar contra el emulador

```powershell
firebase emulators:start --only auth,firestore --project demo-stop
```

```powershell
flutter run --dart-define=EMULADOR=10.0.2.2
```

`10.0.2.2` es el PC visto desde el emulador de Android. Con un móvil físico, usa la IP del PC en la red local.

## Release

Requiere `google-services.json` y `android/key.properties`, con `storePassword`,
`keyPassword`, `keyAlias` y `storeFile`:

```powershell
.\tool\build_release.ps1
```
