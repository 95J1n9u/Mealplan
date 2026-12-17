import java.io.FileInputStream
import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// 앱 전용 서명키: PC에서 make_signing_key.bat으로 만들면 android/key.properties가 생겨요.
// key.properties와 키 파일은 git에 올리지 않아요. 없으면(클라우드 등) 기본 디버그 키로 서명해요.
val keyPropsFile = rootProject.file("key.properties")
val keyProps = Properties().apply {
    if (keyPropsFile.exists()) FileInputStream(keyPropsFile).use { load(it) }
}
val hasUploadKey = keyPropsFile.exists()

// flutter build --dart-define 값 (Flutter가 base64로 묶어 넘겨줘요). 카카오 네이티브 앱 키를 여기서 읽어요.
val dartDefines: Map<String, String> =
    (project.findProperty("dart-defines") as String?)
        ?.split(",")
        ?.mapNotNull {
            val pair = String(Base64.getDecoder().decode(it))
            val i = pair.indexOf('=')
            if (i > 0) pair.substring(0, i) to pair.substring(i + 1) else null
        }
        ?.toMap()
        ?: emptyMap()

android {
    namespace = "com.jingu.mealplan"
    // 알림 플러그인(flutter_local_notifications)이 SDK 37 이상을 요구해요.
    compileSdk = maxOf(flutter.compileSdkVersion, 37)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // 끼니 기록 알림(flutter_local_notifications)이 예약 알림에 써요
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        applicationId = "com.jingu.mealplan"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["kakaoNativeAppKey"] = dartDefines["KAKAO_NATIVE_APP_KEY"] ?: ""
    }

    signingConfigs {
        if (hasUploadKey) {
            create("upload") {
                storeFile = file(keyProps.getProperty("storeFile"))
                storePassword = keyProps.getProperty("storePassword")
                keyAlias = keyProps.getProperty("keyAlias")
                keyPassword = keyProps.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        // 디버그 APK도 같은 키로 서명해서, 카카오에 등록한 키 해시가 개발·출시 내내 같아요.
        debug {
            if (hasUploadKey) signingConfig = signingConfigs.getByName("upload")
        }
        release {
            signingConfig = signingConfigs.getByName(if (hasUploadKey) "upload" else "debug")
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
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
