package milang.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch
import milang.model.RunResult
import milang.service.VeriLangService
import java.io.File
import javax.swing.JFileChooser
import javax.swing.filechooser.FileNameExtensionFilter

@Composable
fun MainWindow() {

    val service = remember { VeriLangService() }
    val scope = rememberCoroutineScope()

    var filePath by remember { mutableStateOf("") }
    var result by remember { mutableStateOf<RunResult?>(null) }
    var running by remember { mutableStateOf(false) }

    val green = Color(0xFF2E7D32)
    val red = Color(0xFFC62828)
    val yellow = Color(0xFFF57F17)
    val blue = Color(0xFF90CAF9)

    val bg = Color(0xFF1E1E1E)
    val surface = Color(0xFF2D2D2D)
    val text = Color(0xFFEEEEEE)

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(bg)
            .padding(24.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp)
    ) {

        Text(
            "Objectilang — Language Analyzer",
            color = text,
            fontSize = 24.sp
        )

        Text(
            "Selecciona un archivo Objectilang para analizarlo.",
            color = Color.LightGray,
            fontSize = 14.sp
        )

        // Selección del archivo
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {

            OutlinedTextField(
                value = filePath,
                onValueChange = { filePath = it },
                label = {
                    Text("Ruta del archivo (.ol)", color = Color.Gray)
                },
                modifier = Modifier.weight(1f),
                singleLine = true,
                colors = OutlinedTextFieldDefaults.colors(
                    focusedTextColor = text,
                    unfocusedTextColor = text,
                    focusedBorderColor = blue,
                    unfocusedBorderColor = Color.Gray
                ),
                textStyle = LocalTextStyle.current.copy(
                    fontFamily = FontFamily.Monospace
                )
            )

            Button(
                onClick = {
                    val chooser = JFileChooser().apply {
                        fileFilter = FileNameExtensionFilter(
                            "Archivos Objectilang (*.ol)",
                            "ol"
                        )
                        currentDirectory = File(System.getProperty("user.home"))
                    }

                    if (
                        chooser.showOpenDialog(null) ==
                        JFileChooser.APPROVE_OPTION
                    ) {
                        filePath = chooser.selectedFile.absolutePath
                        result = null
                    }
                },
                colors = ButtonDefaults.buttonColors(
                    containerColor = Color(0xFF455A64)
                )
            ) {
                Text("Buscar")
            }

            Button(
                onClick = {
                    scope.launch {
                        running = true

                        try {
                            result = service.run(filePath.trim())
                        } finally {
                            running = false
                        }
                    }
                },
                enabled = filePath.isNotBlank() && !running,
                colors = ButtonDefaults.buttonColors(
                    containerColor = Color(0xFF1565C0)
                )
            ) {
                if (running) {
                    CircularProgressIndicator(
                        modifier = Modifier.size(18.dp),
                        color = text,
                        strokeWidth = 2.dp
                    )
                } else {
                    Text("Ejecutar")
                }
            }
        }

        // Resultados del análisis
        result?.let { r ->

            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .weight(1f, fill = false)
                    .verticalScroll(rememberScrollState())
                    .background(surface, RoundedCornerShape(8.dp))
                    .padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {

                Text(
                    "Resultados del análisis",
                    color = text,
                    fontSize = 18.sp
                )

                // Estados del procesamiento
                Row(
                    horizontalArrangement = Arrangement.spacedBy(12.dp)
                ) {
                    StatusChip("Parser", r.parseOk, green, red)
                    StatusChip(
                        "TypeChecker",
                        if (r.parseOk) r.typeCheckOk else null,
                        green,
                        yellow
                    )
                    StatusChip("Resultado", r.success, green, red)
                }

                // Lista de módulos
                if (r.modules.isNotEmpty()) {
                    SectionBox(
                        "Módulos encontrados",
                        r.modules.joinToString("\n") { "• $it" },
                        blue
                    )
                }

                // Resumen
                if (r.resumen.isNotBlank()) {
                    SectionBox(
                        "Resumen",
                        r.resumen,
                        Color.LightGray
                    )
                }

                // Archivo JSON generado
                if (r.astFile.isNotBlank()) {
                    SectionBox(
                        "AST exportado a JSON",
                        r.astFile.removePrefix("|").removeSuffix("|"),
                        blue
                    )
                }

                // Error de parsing u otros errores generales
                if (r.error.isNotBlank()) {
                    SectionBox(
                        "Error",
                        r.error,
                        red
                    )
                }

                // Errores de tipos
                if (r.typeErrors.isNotEmpty()) {
                    SectionBox(
                        "Errores de tipos",
                        r.typeErrors.joinToString("\n"),
                        yellow
                    )
                }

                // Errores semánticos
                if (r.semanticErrors.isNotEmpty()) {
                    SectionBox(
                        "Errores semánticos",
                        r.semanticErrors.joinToString("\n"),
                        yellow
                    )
                }

                // Salida del programa
                if (r.output.isNotEmpty()) {
                    SectionBox(
                        "Output",
                        r.output.joinToString("\n"),
                        green
                    )
                }
            }
        }
    }
}


// Indicador de estado OK / FAIL
@Composable
private fun StatusChip(
    label: String,
    ok: Boolean?,
    okColor: Color,
    failColor: Color
) {
    val color = when (ok) {
        true -> okColor
        false -> failColor
        null -> Color.LightGray
    }

    val status = when (ok) {
        true -> "OK"
        false -> "FAIL"
        null -> "N/A"
    }

    Box(
        modifier = Modifier
            .background(
                color.copy(alpha = 0.2f),
                RoundedCornerShape(4.dp)
            )
            .padding(horizontal = 10.dp, vertical = 6.dp)
    ) {
        Text(
            "$label: $status",
            color = color,
            fontSize = 12.sp
        )
    }
}


// Panel de información
@Composable
private fun SectionBox(
    title: String,
    content: String,
    color: Color
) {
    Column(
        verticalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        Text(
            title,
            color = color,
            fontSize = 13.sp
        )

        Box(
            modifier = Modifier
                .fillMaxWidth()
                .background(
                    color.copy(alpha = 0.07f),
                    RoundedCornerShape(4.dp)
                )
                .padding(10.dp)
                .heightIn(max = 180.dp)
                .verticalScroll(rememberScrollState())
        ) {
            Text(
                content,
                color = Color(0xFFEEEEEE),
                fontFamily = FontFamily.Monospace,
                fontSize = 13.sp
            )
        }
    }
}