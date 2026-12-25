import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("kotlin-android")
    id("com.google.gms.google-services")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("app/key.properties")

if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // enableEdgeToEdge() in MainActivity. 1.8+ is required; plugins may resolve higher.
    implementation("androidx.activity:activity-ktx:1.10.1")
    constraints {
        // posthog_flutter 5.55.0 requests com.posthog:posthog-android:[3.71.0,4.0.0).
        // A range makes Gradle list Maven Central on every dynamic-version refresh.
        // Pin the versions this tree already resolves so release builds stay reproducible.
        implementation("com.posthog:posthog-android") {
            version {
                strictly("3.77.1")
            }
            because("posthog_flutter declares an open Android SDK range")
        }
        implementation("com.posthog:posthog") {
            version {
                strictly("6.49.1")
            }
            because("posthog-android 3.77.1 depends on this core version")
        }
    }
}

android {
    namespace = "practice.upsc.indiaapps.com.upscmcqpractice"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "practice.upsc.indiaapps.com.upscmcqpractice"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // PostHog Flutter requires minSdk 23+.
        minSdk = maxOf(flutter.minSdkVersion, 23)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (keystorePropertiesFile.exists()) {
            create("release") {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        release {
            // Play Console: "Improve your app's memory and performance with R8".
            // Code shrinking plus resource shrinking. AGP 9 also runs optimized
            // resource shrinking when isShrinkResources is true.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
            if (keystorePropertiesFile.exists()) {
                signingConfig = signingConfigs.getByName("release")
            }
        }
    }

    // Play requires 16 KB page support for updates targeting Android 15+.
    // Uncompressed JNI libs are what AGP 8.5.1+ zip-aligns to 16 KB.
    // flutter.ndkVersion is NDK r28, which aligns ELF segments to 16 KB.
    packaging {
        jniLibs {
            useLegacyPackaging = false
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

flutter {
    source = "../.."
}
