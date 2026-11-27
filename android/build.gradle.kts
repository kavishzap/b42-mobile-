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

// The printer plugin still compiles against Android 31. Its AndroidX libraries need 36.
subprojects {
    pluginManager.withPlugin("com.android.library") {
        val components = extensions.findByName("androidComponents") ?: return@withPlugin
        val finalize = components.javaClass.methods.firstOrNull { method ->
            method.name == "finalizeDsl" &&
                method.parameterTypes.size == 1 &&
                method.parameterTypes[0].name == "org.gradle.api.Action"
        } ?: return@withPlugin
        val actionType = finalize.parameterTypes[0]
        val action = java.lang.reflect.Proxy.newProxyInstance(
            actionType.classLoader,
            arrayOf(actionType),
        ) { _, method, args ->
            if (method.name == "execute" && args != null && args.isNotEmpty()) {
                val android = args[0]
                val setter = android.javaClass.methods.firstOrNull { candidate ->
                    candidate.name == "setCompileSdk" && candidate.parameterTypes.size == 1
                }
                setter?.invoke(android, 36)
            }
            null
        }
        finalize.invoke(components, action)
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
