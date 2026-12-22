import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
    id("org.jetbrains.kotlin.plugin.compose")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasReleaseSigning = keystorePropertiesFile.exists()

if (hasReleaseSigning) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "com.dulcegestion.mobile"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        compose = true
        buildConfig = true
        resValues = true
    }

    defaultConfig {
        applicationId = "com.dulcegestion.mobile"
        minSdk = maxOf(flutter.minSdkVersion, 23)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    flavorDimensions += "environment"
    productFlavors {
        create("production") {
            dimension = "environment"
            applicationId = "com.dulcegestion.mobile"
            resValue("string", "app_name", "DulceGestión")
            buildConfigField("String", "FLAVOR_ENV", "\"production\"")
            buildConfigField("String", "AUTHORIZED_API_URL", "\"https://cadena-reposteria.onrender.com\"")
        }
        // App normal de demostración: misma identidad que Production
        // (com.dulcegestion.mobile, "DulceGestión"), backend Staging Sandbox.
        create("demo") {
            dimension = "environment"
            applicationId = "com.dulcegestion.mobile"
            resValue("string", "app_name", "DulceGestión")
            buildConfigField("String", "FLAVOR_ENV", "\"demo\"")
            buildConfigField("String", "AUTHORIZED_API_URL", "\"https://dulcegestion-staging-v365.onrender.com\"")
        }
        create("staging") {
            dimension = "environment"
            applicationId = "com.dulcegestion.mobile.staging"
            resValue("string", "app_name", "DulceGestión Demo")
            buildConfigField("String", "FLAVOR_ENV", "\"staging\"")
            buildConfigField("String", "AUTHORIZED_API_URL", "\"https://dulcegestion-staging-v365.onrender.com\"")
        }
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true

            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )

            if (hasReleaseSigning) {
                signingConfig = signingConfigs.getByName("release")
            }
        }
    }
}

dependencies {
    implementation("androidx.credentials:credentials:1.3.0")
    implementation("androidx.credentials:credentials-play-services-auth:1.3.0")
    implementation("com.google.android.libraries.identity.googleid:googleid:1.1.1")
    implementation("androidx.browser:browser:1.8.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.8.1")

    // Jetpack Compose (requerido por Mercado Pago Core Methods PCI Fields)
    implementation(platform("androidx.compose:compose-bom:2024.12.01"))
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.activity:activity-compose:1.9.3")

    // Mercado Pago Android SDK oficial (BOM 1.0.4 + core-methods)
    implementation(platform("com.mercadopago.android.sdk:sdk-android-bom:1.0.4"))
    implementation("com.mercadopago.android.sdk:core-methods")
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
