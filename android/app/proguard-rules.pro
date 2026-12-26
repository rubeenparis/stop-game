# REQ-111: Firebase Auth escribe el uid con Log.d; en release se eliminan los
# logs de depuración de todas las librerías. Flutter incluye este archivo solo.
-assumenosideeffects class android.util.Log {
    public static int v(...);
    public static int d(...);
}
