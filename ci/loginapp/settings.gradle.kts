// Kleine Test-App mit Login-Formular – nur für die Emulator-Tests (Autofill).
pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}
dependencyResolutionManagement {
    repositories {
        google()
        mavenCentral()
    }
}
plugins {
    id("com.android.application") version "9.3.1" apply false
}
rootProject.name = "minta-testlogin"
include(":app")
