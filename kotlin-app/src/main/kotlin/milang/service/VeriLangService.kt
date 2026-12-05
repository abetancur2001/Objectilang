package milang.service

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import milang.model.RunResult
import java.io.File
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

class VeriLangService {

    private val json = Json {
        ignoreUnknownKeys = true
        isLenient = true
    }

    // Localizar la raíz del proyecto Objectilang.
    // Funciona tanto si la aplicación se ejecuta desde
    // la raíz como desde kotlin-app.

    private fun findProjectRoot(): File {
        var current = File(System.getProperty("user.dir")).canonicalFile

        while (true) {
            val hasPom = current.resolve("pom.xml").isFile
            val hasManifest = current.resolve("META-INF/RASCAL.MF").isFile
            val hasRunner = current.resolve(
                "src/main/rascal/RunnerJson.rsc"
            ).isFile

            if (hasPom && hasManifest && hasRunner) {
                return current
            }

            current = current.parentFile
                ?: throw IllegalStateException(
                    "No se encontró la raíz del proyecto Objectilang."
                )
        }
    }

    // Localizar el JAR de Rascal descargado por Maven.

    private fun findRascalJar(): File {
        val home = System.getProperty("user.home")

        return File(
            home,
            ".m2/repository/org/rascalmpl/rascal/0.43.0/rascal-0.43.0.jar"
        )
    }

    // Localizar Java utilizando el JDK actual.

    private fun findJava(): String {
        val javaName = if (
            System.getProperty("os.name").startsWith("Windows", true)
        ) {
            "java.exe"
        } else {
            "java"
        }

        val javaFile = File(
            File(System.getProperty("java.home"), "bin"),
            javaName
        )

        return if (javaFile.exists()) javaFile.absolutePath else "java"
    }

    // Ejecutar Rascal como proceso externo.

    private fun executeRascal(file: File): Pair<String, String> {

        val projectRoot = findProjectRoot()
        val rascalJar = findRascalJar()

        if (!rascalJar.exists()) {
            throw RuntimeException(
                "No se encontró el JAR de Rascal: ${rascalJar.absolutePath}"
            )
        }

        // Convertir el archivo Objectilang a URI.

        val rawUri = file.toURI().toASCIIString()

        val fileUri = if (
            rawUri.startsWith("file:/") &&
            !rawUri.startsWith("file:///")
        ) {
            rawUri.replaceFirst("file:/", "file:///")
        } else {
            rawUri
        }

        // Este comando reproduce exactamente la ejecución
        // que comprobamos previamente en PowerShell.

        val command = listOf(
            findJava(),
            "-Dfile.encoding=UTF-8",
            "-jar",
            rascalJar.absolutePath,
            "RunnerJson",
            fileUri
        )

        println("[VeriLangService] Ejecutando Rascal...")
        println("[VeriLangService] Proyecto: ${projectRoot.absolutePath}")
        println("[VeriLangService] Archivo: $fileUri")

        val process = ProcessBuilder(command)
            .directory(projectRoot)
            .redirectErrorStream(false)
            .start()

        process.outputStream.close()

        // Leer stdout y stderr simultáneamente.

        val executor = Executors.newFixedThreadPool(2)

        try {
            val stdoutFuture = executor.submit<String> {
                process.inputStream.bufferedReader(Charsets.UTF_8).use {
                    it.readText()
                }
            }

            val stderrFuture = executor.submit<String> {
                process.errorStream.bufferedReader(Charsets.UTF_8).use {
                    it.readText()
                }
            }

            val finished = process.waitFor(180, TimeUnit.SECONDS)

            if (!finished) {
                process.destroyForcibly()
                throw RuntimeException(
                    "Rascal superó el límite de 180 segundos."
                )
            }

            val stdout = stdoutFuture.get()
            val stderr = stderrFuture.get()

            println("[VeriLangService] Exit code: ${process.exitValue()}")

            if (stderr.isNotBlank()) {
                println("[VeriLangService] STDERR:\n$stderr")
            }

            return Pair(stdout, stderr)

        } finally {
            executor.shutdownNow()
        }
    }

    // Método principal que utilizará la interfaz gráfica.

    suspend fun run(filePath: String): RunResult =
        withContext(Dispatchers.IO) {

            try {

                if (filePath.isBlank()) {
                    return@withContext RunResult(
                        error = "Selecciona un archivo Objectilang."
                    )
                }

                val file = File(filePath).canonicalFile

                if (!file.exists() || !file.isFile) {
                    return@withContext RunResult(
                        error = "No se encontró el archivo: $filePath"
                    )
                }

                if (file.extension.lowercase() != "ol") {
                    return@withContext RunResult(
                        error = "El archivo debe tener extensión .ol"
                    )
                }

                val (stdout, stderr) = executeRascal(file)

                // La consola de Rascal puede imprimir información
                // antes del JSON. Extraemos únicamente la respuesta.

                val jsonResult = extractJson(stdout)

                if (jsonResult == null) {
                    return@withContext RunResult(
                        error = """
                            Rascal no produjo una respuesta JSON válida.

                            STDOUT:
                            $stdout

                            STDERR:
                            $stderr
                        """.trimIndent()
                    )
                }

                json.decodeFromString<RunResult>(jsonResult)

            } catch (e: Exception) {

                println("[VeriLangService] Error: ${e.message}")

                RunResult(
                    error = e.message ?: "Error desconocido al ejecutar Rascal."
                )
            }
        }

    // Extraer el objeto JSON que contiene la clave success.

    private fun extractJson(output: String): String? {

        val clean = output.replace(
            Regex("\u001B\\[[;\\d]*m"),
            ""
        )

        var start = 0

        while (start < clean.length) {

            val brace = clean.indexOf('{', start)

            if (brace == -1) break

            var depth = 0
            var inString = false
            var escaped = false
            var end = -1

            for (i in brace until clean.length) {

                val c = clean[i]

                if (escaped) {
                    escaped = false
                    continue
                }

                if (c == '\\' && inString) {
                    escaped = true
                    continue
                }

                if (c == '"') {
                    inString = !inString
                    continue
                }

                if (!inString) {

                    if (c == '{') depth++

                    if (c == '}') {
                        depth--

                        if (depth == 0) {
                            end = i
                            break
                        }
                    }
                }
            }

            if (end != -1) {

                val candidate = clean.substring(brace, end + 1)

                try {
                    val parsed = Json.parseToJsonElement(candidate)

                    if (
                        parsed is JsonObject &&
                        parsed.containsKey("success")
                    ) {
                        return candidate
                    }

                } catch (_: Exception) {
                    // Continuar buscando otro objeto JSON.
                }
            }

            start = brace + 1
        }

        return null
    }
}