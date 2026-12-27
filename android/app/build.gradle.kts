import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Khóa ký bản phát hành nằm trong android/key.properties, không đưa lên git.
val keystore = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}

// Khóa Google Maps cho mục Street View. Để trống thì app khóa mục đó.
val mapsApiKey = providers.gradleProperty("MAPS_API_KEY").getOrElse("")

android {
    namespace = "vn.wiseedu.gplx_tuhoc"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    buildFeatures {
        buildConfig = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "vn.wiseedu.gplx_tuhoc"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // Mặc định là mã ứng dụng thử của Google.
        manifestPlaceholders["admobAppId"] =
            providers.gradleProperty("ADMOB_APP_ID").orNull
                ?: "ca-app-pub-3940256099942544~3347511713"
        manifestPlaceholders["mapsApiKey"] = mapsApiKey
        buildConfigField("boolean", "HAS_MAPS_KEY", "${mapsApiKey.isNotEmpty()}")
    }

    signingConfigs {
        if (!keystore.isEmpty) {
            create("release") {
                storeFile = rootProject.file(keystore.getProperty("storeFile"))
                storePassword = keystore.getProperty("storePassword")
                keyAlias = keystore.getProperty("keyAlias")
                keyPassword = keystore.getProperty("keyPassword")
            }
        }
    }

    // Bản gửi thẳng cho điện thoại: nén thư viện để file nhỏ. Google Play tự
    // nén khi phân phối nên bản .aab không cần.
    if (providers.gradleProperty("SIDELOAD").isPresent) {
        packaging.jniLibs.useLegacyPackaging = true
    }

    buildTypes {
        release {
            // Không có khóa thì ký bằng khóa debug để cài thử; Google Play sẽ từ chối bản này.
            signingConfig = signingConfigs.findByName("release")
                ?: signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    implementation("com.google.android.gms:play-services-maps:20.1.0")
    testImplementation("junit:junit:4.13.2")
}
