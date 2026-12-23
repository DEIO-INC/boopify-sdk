package dev.boopify.example

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import dev.boopify.compose.BopIcon
import dev.boopify.compose.BopState
import dev.boopify.compose.BopStyle
import dev.boopify.compose.BopTrigger

/** Copy into an Activity's setContent. Each row shows every state for one style. */
@Composable
fun BopIconExample() {
    var dark by remember { mutableStateOf(false) }
    var motion by remember { mutableStateOf(true) }
    var sound by remember { mutableStateOf(false) }
    var scrub by remember { mutableStateOf(false) }
    var replay by remember { mutableIntStateOf(0) }
    val text = TextStyle(color = if (dark) Color.White else Color(0xff202023))
    Column(Modifier.fillMaxSize().background(if (dark) Color(0xff1a1920) else Color.White)
        .windowInsetsPadding(WindowInsets.safeDrawing)
        .verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
        BasicText("Boopify • native Compose", style = text)
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            BasicText("Dark: $dark", Modifier.clickable { dark = !dark }, text)
            BasicText("Motion: $motion", Modifier.clickable { motion = !motion }, text)
        }
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            BasicText("Sound: $sound", Modifier.clickable { sound = !sound }, text)
            BasicText("Scrub: $scrub", Modifier.clickable { scrub = !scrub }, text)
            BasicText("Replay", Modifier.clickable { replay++ }, text)
        }
        BasicText("Tap the left icon; Replay drives the manual icon. Scrub holds action at 38%.", style = text)
        Row(horizontalArrangement = Arrangement.spacedBy(24.dp)) {
            BopIcon("download", size = 64.dp, dark = dark, label = "Tap download", sound = sound, motion = motion)
            BopIcon("download", size = 64.dp, dark = dark, label = "Manual download", sound = sound,
                motion = motion, trigger = BopTrigger.Manual, playKey = replay, progress = if (scrub) .38f else null)
            BopIcon("check-circle", size = 64.dp, dark = dark, label = "Saved result", sound = sound,
                motion = motion, state = BopState.Success, playKey = replay)
        }
        BasicText("Idle · Action · Pending · Success · Error", style = text)
        BopStyle.entries.forEach { style ->
            BasicText(style.name, style = text)
            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                BopState.entries.forEach { state ->
                    BopIcon("download", style = style, size = 56.dp, dark = dark, state = state,
                        trigger = BopTrigger.Manual, motion = motion, playKey = replay,
                        progress = if (scrub) .38f else null, label = "${style.name} ${state.name}")
                }
            }
        }
    }
}
