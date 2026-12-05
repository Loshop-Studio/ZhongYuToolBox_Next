plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "cn.com.loshop.zhongyu_toolbox.pluginhost"
    compileSdk = 35

    defaultConfig {
        applicationId = "cn.com.loshop.zhongyu_toolbox.pluginhost"
        minSdk = 23
        // W^X: target 28 才允许 exec 自己的 data 目录，不能随便升。
        targetSdk = 28
        versionCode = 1
        versionName = "1.0.0"
    }

    buildFeatures {
        aidl = true
        buildConfig = true
    }

    val keystorePath = System.getenv("ANDROID_KEYSTORE_PATH")
    signingConfigs {
        if (!keystorePath.isNullOrBlank()) {
            create("release") {
                storeFile = file(keystorePath)
                storePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("ANDROID_KEY_ALIAS")
                keyPassword = System.getenv("ANDROID_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            if (!keystorePath.isNullOrBlank()) {
                signingConfig = signingConfigs.getByName("release")
            }
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = "17"
    }

    lint {
        // target 28 是刻意选择：Android 10+ 只有 target<=28 才能 exec 自己的
        // data 目录，插件主机不能跟随 Play 的 target 要求。
        disable += "ExpiredTargetSdkVersion"
        checkReleaseBuilds = false
    }
}
