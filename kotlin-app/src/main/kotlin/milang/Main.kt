package milang

import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Window
import androidx.compose.ui.window.application
import androidx.compose.ui.window.rememberWindowState
import milang.ui.MainWindow

fun main() = application {

    Window(
        onCloseRequest = ::exitApplication,
        title = "Objectilang",
        state = rememberWindowState(
            width = 950.dp,
            height = 700.dp
        )
    ) {
        MainWindow()
    }
}