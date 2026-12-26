import java.util.Properties
import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    id("com.android.application")
    id("kotlin-android")
    // El plugin de Flutter debe aplicarse después de los de Android y Kotlin.
    id("dev.flutter.flutter-gradle-plugin")
}

// D-063: google-services.json no se versiona. El plugin solo se aplica si existe,
// para que el proyecto compile sin él (tests, emulador).
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
} else {
    logger.warn("AVISO: falta android/app/google-services.json (ver README.md).")
}

// D-064: la firma de release se lee de android/key.properties (fuera de git).
val keyPropertiesFile = rootProject.file("key.properties")
val keyProperties = Properties().apply {
    if (keyPropertiesFile.exists()) keyPropertiesFile.inputStream().use { load(it) }
}
val tieneFirmaRelease = keyPropertiesFile.exists()

android {
    namespace = "com.rubenparis.stop"
    compileSdk = 36 // androidx.core reciente lo exige
    ndkVersion = "27.0.12077973" // exigido por los plugins de Firebase

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    defaultConfig {
        // Confirmado en P-02.
        applicationId = "com.rubenparis.stop"
        minSdk = 24 // D-066: mínimo de firebase_auth (Android 7.0)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (tieneFirmaRelease) {
            create("release") {
                storeFile = file(keyProperties.getProperty("storeFile"))
                storePassword = keyProperties.getProperty("storePassword")
                keyAlias = keyProperties.getProperty("keyAlias")
                keyPassword = keyProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (tieneFirmaRelease) {
                signingConfigs.getByName("release")
            } else {
                logger.warn("AVISO: falta android/key.properties; no se podrá generar la release (ver README.md).")
                signingConfigs.getByName("debug")
            }
            isMinifyEnabled = true
            isShrinkResources = true
        }
    }
}

// Proyecto privado: no se generan APK de release sin la clave de firma y la
// configuración de Firebase del propietario (ninguna de las dos se versiona).
gradle.taskGraph.whenReady {
    val hayRelease = allTasks.any {
        it.project == project && (it.name == "packageRelease" || it.name == "bundleRelease")
    }
    if (hayRelease && (!tieneFirmaRelease || !file("google-services.json").exists())) {
        throw GradleException(
            "Release bloqueada: faltan android/key.properties o android/app/google-services.json.")
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(JvmTarget.JVM_11)
    }
}

flutter {
    source = "../.."
}
