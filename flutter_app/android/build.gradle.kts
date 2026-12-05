import com.android.build.api.variant.LibraryAndroidComponentsExtension


allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

// Match the Java target to the Kotlin target declared by maplibre_gl 0.28.1.
project(":maplibre_gl") {
    pluginManager.withPlugin("com.android.library") {
        extensions.getByType<LibraryAndroidComponentsExtension>().finalizeDsl {
            it.compileOptions.sourceCompatibility = JavaVersion.VERSION_21
            it.compileOptions.targetCompatibility = JavaVersion.VERSION_21
        }
    }
}
