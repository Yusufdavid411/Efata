import com.android.build.api.dsl.ApplicationExtension
import java.io.FileInputStream
import java.util.Properties
import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val localProperties = Properties()
val localPropertiesFile = rootProject.file("local.properties")
if (localPropertiesFile.exists()) {
    localProperties.load(FileInputStream(localPropertiesFile))
}

val googleMapsAndroidApiKey =
    localProperties.getProperty("GOOGLE_MAPS_ANDROID_API_KEY")
        ?: (project.findProperty("GOOGLE_MAPS_ANDROID_API_KEY") as String?)
        ?: System.getenv("GOOGLE_MAPS_ANDROID_API_KEY")
        ?: ""

val googleRoutesApiKey =
    localProperties.getProperty("GOOGLE_ROUTES_API_KEY")
        ?: (project.findProperty("GOOGLE_ROUTES_API_KEY") as String?)
        ?: System.getenv("GOOGLE_ROUTES_API_KEY")
        ?: ""

configurations.configureEach {
    exclude(group = "com.google.android.gms", module = "play-services-maps")
}

extensions.configure<ApplicationExtension> {
    namespace = "com.efata.logistics"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.efata.logistics"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["GOOGLE_MAPS_ANDROID_API_KEY"] = googleMapsAndroidApiKey
        manifestPlaceholders["GOOGLE_ROUTES_API_KEY"] = googleRoutesApiKey
    }

    buildTypes {
        getByName("debug") {
            localProperties.getProperty("GOOGLE_ROUTES_ANDROID_DEBUG_API_KEY")
                ?.takeIf { it.isNotBlank() }
                ?.let { manifestPlaceholders["GOOGLE_ROUTES_API_KEY"] = it }
        }
        getByName("release") {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(JvmTarget.JVM_17)
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs_nio:2.1.5")
}
