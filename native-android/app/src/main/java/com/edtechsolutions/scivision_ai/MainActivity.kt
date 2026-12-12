package com.edtechsolutions.scivision_ai

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Bundle
import android.content.Context
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.util.Locale
import kotlin.math.*

private val Bg = Color(0xFF0B0E14)
private val Panel = Color(0xFF10141E)
private val Key = Color(0xFF1C2230)
private val Sci = Color(0xFF141824)
private val Blue = Color(0xFF60A5FA)
private val PaleBlue = Color(0xFF93C5FD)
private const val GEMINI_ENDPOINT = "https://calculator-gemini-proxy.vercel.app/api/gemini"

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.statusBarColor = android.graphics.Color.rgb(11,14,20)
        window.navigationBarColor = android.graphics.Color.rgb(11,14,20)
        setContent { SciVisionApp(this) }
    }
}

private data class HistoryEntry(val expression: String, val result: String, val timestamp: Long)
private data class ChatMessage(
    val user: Boolean, val text: String, val steps: List<String> = emptyList(),
    val note: String? = null, val executable: String? = null, val error: Boolean = false
)

@Composable
private fun SciVisionApp(context: Context) {
    var splash by remember { mutableStateOf(true) }
    LaunchedEffect(Unit) { kotlinx.coroutines.delay(2200); splash = false }
    MaterialTheme(colorScheme = darkColorScheme(
        primary = Blue, background = Bg, surface = Panel,
        onBackground = Color.White, onSurface = Color.White
    )) {
        Surface(Modifier.fillMaxSize(), color = Bg) {
            if (splash) SplashScreen() else CalculatorScreen(context)
        }
    }
}

@Composable
private fun SplashScreen() {
    Box(Modifier.fillMaxSize().background(
        androidx.compose.ui.graphics.Brush.linearGradient(listOf(Color(0xFF101D3A), Bg, Color(0xFF071A36)))
    ), contentAlignment = Alignment.Center) {
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Box(Modifier.size(116.dp).clip(RoundedCornerShape(28.dp))
                .background(Color(0xFF162B55)).border(1.dp, Color(0xFF42BDF5), RoundedCornerShape(28.dp)),
                contentAlignment = Alignment.Center) {
                Text("∑", color = Color(0xFF8BE9FF), fontSize = 64.sp, fontWeight = FontWeight.Bold)
            }
            Spacer(Modifier.height(28.dp))
            Text("SciVision AI", fontSize = 28.sp, fontWeight = FontWeight.Bold)
            Spacer(Modifier.height(10.dp))
            Text("SCIENTIFIC CALCULATOR", color = Color(0xFF8AB8F5), fontSize = 11.sp, letterSpacing = 2.sp)
            Spacer(Modifier.height(44.dp))
            Text("Developed by", color = Color.LightGray, fontSize = 13.sp)
            Text("EDITEK SOLUTIONS", color = PaleBlue, fontSize = 15.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.5.sp)
        }
    }
}

@Composable
private fun CalculatorScreen(context: Context) {
    val engine = remember { ScientificMathEngine() }
    val prefs = remember { context.getSharedPreferences("scivision_native", Context.MODE_PRIVATE) }
    var expression by remember { mutableStateOf("") }
    var result by remember { mutableStateOf("0") }
    var preview by remember { mutableStateOf("") }
    var error by remember { mutableStateOf<String?>(null) }
    var unit by remember { mutableStateOf(AngleUnit.DEG) }
    var ans by remember { mutableDoubleStateOf(0.0) }
    var memory by remember { mutableDoubleStateOf(0.0) }
    var hasMemory by remember { mutableStateOf(false) }
    var second by remember { mutableStateOf(false) }
    var hyper by remember { mutableStateOf(false) }
    var showAi by remember { mutableStateOf(false) }
    var showGraph by remember { mutableStateOf(false) }
    var showHistory by remember { mutableStateOf(false) }
    var prompt by remember { mutableStateOf("") }
    var modelMode by remember { mutableStateOf("auto") }
    var loading by remember { mutableStateOf(false) }
    var pendingImage by remember { mutableStateOf<ByteArray?>(null) }
    var pendingImageName by remember { mutableStateOf<String?>(null) }
    var pendingMime by remember { mutableStateOf("image/jpeg") }
    val messages = remember { mutableStateListOf<ChatMessage>() }
    val history = remember {
        val arr = runCatching { JSONArray(prefs.getString("history", "[]")) }.getOrElse { JSONArray() }
        mutableStateListOf<HistoryEntry>().apply {
            for (i in 0 until arr.length()) {
                val o = arr.optJSONObject(i) ?: continue
                add(HistoryEntry(o.optString("expression"), o.optString("result"), o.optLong("timestamp")))
            }
        }
    }
    val scope = rememberCoroutineScope()
    fun updatePreview() {
        if (expression.isBlank()) { preview = ""; error = null; return }
        try {
            preview = "= " + engine.format(engine.evaluate(expression, unit, ans, memory))
            error = null
        } catch (_: Exception) { preview = "" }
    }
    fun append(token: String) { expression += token; error = null; updatePreview() }
    fun evaluate() {
        if (expression.isBlank()) return
        try {
            val value = engine.evaluate(expression, unit, ans, memory)
            result = engine.format(value); ans = value; preview = ""; error = null
            history.add(0, HistoryEntry(expression, result, System.currentTimeMillis()))
            while (history.size > 100) history.removeAt(history.lastIndex)
            val arr = JSONArray()
            history.forEach { h -> arr.put(JSONObject().put("expression",h.expression).put("result",h.result).put("timestamp",h.timestamp)) }
            prefs.edit().putString("history", arr.toString()).apply()
        } catch (e: Exception) { error = e.message ?: "Math error" }
    }
    fun backspace() {
        if (expression.isEmpty()) return
        val suffixes = listOf("asinh(","acosh(","atanh(","sinh(","cosh(","tanh(","asin(","acos(","atan(","sqrt(","cbrt(","log2(","sin(","cos(","tan(","log(","ln(","abs(","nCr(","nPr(","Ans","mod")
        val suffix = suffixes.firstOrNull { expression.endsWith(it, true) }
        expression = if (suffix != null) expression.dropLast(suffix.length) else expression.dropLast(1)
        updatePreview()
    }
    fun memoryAction(action: String) {
        val current = result.replace(",","").toDoubleOrNull() ?: ans
        when(action) {
            "MC" -> { memory = 0.0; hasMemory = false }
            "MR" -> append(engine.format(memory).replace(",",""))
            "M+" -> { memory += current; hasMemory = true }
            "M-" -> { memory -= current; hasMemory = true }
        }
    }
    fun sendAi(textOverride: String? = null) {
        val typed = (textOverride ?: prompt).trim()
        if ((typed.isEmpty() && pendingImage == null) || loading) return
        val question = typed.ifEmpty { "Please read the attached question, solve it, and explain the answer step by step." }
        if (textOverride == null) prompt = ""
        messages.add(ChatMessage(true, if (pendingImage == null) question else "$question\n[Attached image: ${pendingImageName ?: "question image"}]"))
        showAi = true; loading = true
        val image = pendingImage
        val mime = pendingMime
        scope.launch {
            try {
                val answer = withContext(Dispatchers.IO) {
                    callGemini(question, expression, result, unit, modelMode, image, mime)
                }
                messages.add(ChatMessage(false, answer.optString("summary"),
                    answer.optJSONArray("steps")?.let { a -> (0 until a.length()).map { a.optString(it) } } ?: emptyList(),
                    answer.optString("answer_note").takeIf { it.isNotBlank() && it != "null" },
                    answer.optString("executable_expression").takeIf { it.isNotBlank() && it != "null" }))
                if (image != null) { pendingImage = null; pendingImageName = null }
            } catch (e: Exception) {
                messages.add(ChatMessage(false, e.message ?: "The AI service could not complete the request.", error = true))
            } finally { loading = false }
        }
    }

    val gallery = rememberLauncherForActivityResult(ActivityResultContracts.GetContent()) { uri ->
        if (uri != null) runCatching {
            context.contentResolver.openInputStream(uri)?.use { it.readBytes() }
        }.onSuccess { bytes ->
            if (bytes != null) { pendingImage = prepareImage(bytes); pendingImageName = "Selected image"; pendingMime = "image/jpeg"; showAi = true }
        }.onFailure { error = "Could not open image: ${it.message}" }
    }
    val camera = rememberLauncherForActivityResult(ActivityResultContracts.TakePicturePreview()) { bitmap: Bitmap? ->
        if (bitmap != null) {
            val stream = ByteArrayOutputStream()
            bitmap.compress(Bitmap.CompressFormat.JPEG, 82, stream)
            pendingImage = prepareImage(stream.toByteArray()); pendingImageName = "Camera photo"; pendingMime = "image/jpeg"; showAi = true
        }
    }

    if (showGraph) {
        GraphScreen(engine, onBack = { showGraph = false })
        return
    }

    Column(Modifier.fillMaxSize().background(Bg)) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(unit.name, color = PaleBlue, modifier = Modifier.clip(RoundedCornerShape(8.dp))
                .background(Color(0xFF17253B)).clickable {
                    unit = AngleUnit.values()[(unit.ordinal + 1) % 3]; updatePreview()
                }.padding(horizontal = 12.dp, vertical = 7.dp))
            if (hasMemory) Text("M", color = Color(0xFF34D399), modifier = Modifier.padding(start = 8.dp))
            Spacer(Modifier.weight(1f))
            TextButton(onClick = { showGraph = true }) { Text("Graph") }
            TextButton(onClick = { showHistory = true }) { Text("History") }
            TextButton(onClick = { showAi = !showAi }) { Text(if (showAi) "Keypad" else "AI Math") }
        }
        Column(Modifier.fillMaxWidth().background(Panel).padding(horizontal = 16.dp, vertical = 12.dp), horizontalAlignment = Alignment.End) {
            BasicTextField(
                value = expression,
                onValueChange = { expression = it; error = null; updatePreview() },
                modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                singleLine = true,
                textStyle = androidx.compose.ui.text.TextStyle(
                    color = if (expression.isEmpty()) Color.White.copy(alpha=.38f) else Color.White.copy(alpha=.78f),
                    fontSize = 22.sp, fontFamily = FontFamily.Monospace, textAlign = TextAlign.End
                ),
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal, imeAction = ImeAction.Done),
                keyboardActions = androidx.compose.foundation.text.KeyboardActions(onDone = { evaluate() }),
                decorationBox = { inner ->
                    if (expression.isEmpty()) Text("0", color=Color.White.copy(alpha=.38f), fontSize=22.sp, fontFamily=FontFamily.Monospace)
                    inner()
                }
            )
            Spacer(Modifier.height(6.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                if (error != null) TextButton(onClick = { sendAi("Why did \"$expression\" fail with error \"$error\", and how can I fix it?") }) { Text("Ask AI") }
                else if (expression.isNotEmpty()) TextButton(onClick = { sendAi("Explain step-by-step how to evaluate: $expression") }) { Text("Explain") }
                Spacer(Modifier.weight(1f))
                Text(error ?: result, color = if (error != null) Color(0xFFFF6B6B) else Color.White,
                    fontSize = if (error != null) 16.sp else 34.sp, fontWeight = FontWeight.SemiBold)
            }
            if (preview.isNotEmpty() && error == null) Text(preview, color = Color(0xFF7FB3FF), fontSize = 14.sp)
        }
        HorizontalDivider(color = Color.White.copy(alpha=.10f))
        if (showAi) {
            Column(Modifier.weight(1f).fillMaxWidth()) {
                Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text("✦ AI Math", color = Color.White.copy(alpha=.75f), modifier = Modifier.weight(1f))
                    var expanded by remember { mutableStateOf(false) }
                    Box {
                        TextButton(onClick = { expanded = true }) { Text(modelMode) }
                        DropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
                            listOf("auto","gemini-3.1-flash-lite","gemini-3.5-flash").forEach { mode ->
                                DropdownMenuItem(text = { Text(mode) }, onClick = { modelMode = mode; expanded = false })
                            }
                        }
                    }
                }
                Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 10.dp)) {
                    listOf("Explain current calculation","Solve step by step","Give a hint").forEach { chip ->
                        AssistChip(onClick = { sendAi(chip) }, label = { Text(chip) }, modifier = Modifier.padding(end = 6.dp))
                    }
                }
                LazyColumn(Modifier.weight(1f).fillMaxWidth().padding(horizontal = 12.dp)) {
                    itemsIndexed(messages) { _, msg ->
                        Column(Modifier.fillMaxWidth().padding(vertical = 5.dp), horizontalAlignment = if (msg.user) Alignment.End else Alignment.Start) {
                            Column(Modifier.widthIn(max = 520.dp).clip(RoundedCornerShape(14.dp))
                                .background(if (msg.user) Color(0xFF1D4ED8) else if (msg.error) Color(0xFF4C1D24) else Color(0xFF171C28))
                                .padding(12.dp)) {
                                Text(msg.text, color = Color.White, fontSize = 14.sp)
                                msg.steps.forEachIndexed { i, step -> Text("${i+1}. $step", color = Color.White.copy(alpha=.82f), fontSize = 13.sp, modifier = Modifier.padding(top=5.dp)) }
                                msg.note?.let { Text("Note: $it", color = PaleBlue, fontSize = 12.sp, modifier = Modifier.padding(top=5.dp)) }
                                msg.executable?.let { expr ->
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Text(expr, color = Color(0xFF6EE7B7), modifier = Modifier.weight(1f))
                                        TextButton(onClick = { expression = expr; showAi = false; evaluate() }) { Text("Calculate") }
                                    }
                                }
                            }
                        }
                    }
                    if (loading) item { LinearProgressIndicator(Modifier.fillMaxWidth().padding(8.dp)) }
                }
                if (pendingImage != null) {
                    Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text("📎 ${pendingImageName ?: "Question image attached"}", color = PaleBlue, modifier = Modifier.weight(1f))
                        TextButton(onClick = { pendingImage = null; pendingImageName = null }) { Text("Remove") }
                    }
                }
                Row(Modifier.fillMaxWidth().padding(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    TextButton(onClick = { gallery.launch("image/*") }, enabled = !loading) { Text("Gallery") }
                    TextButton(onClick = { camera.launch(null) }, enabled = !loading) { Text("Camera") }
                    OutlinedTextField(prompt, onValueChange = { prompt = it }, modifier = Modifier.weight(1f),
                        placeholder = { Text("Ask a question or attach a photo...") }, singleLine = true,
                        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Send),
                        keyboardActions = androidx.compose.foundation.text.KeyboardActions(onSend = { sendAi() }))
                    Spacer(Modifier.width(4.dp))
                    Button(onClick = { sendAi() }, enabled = !loading) { Text("Send") }
                }
            }
        } else {
            Column(Modifier.weight(1f).padding(7.dp), verticalArrangement = Arrangement.spacedBy(5.dp)) {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    listOf("MC","MR","M+","M-","2nd","HYP").forEach { label ->
                        SmallKey(label, active = (label=="2nd" && second)||(label=="HYP"&&hyper), modifier=Modifier.weight(1f)) {
                            when(label) {
                                "2nd" -> second = !second
                                "HYP" -> hyper = !hyper
                                else -> memoryAction(label)
                            }
                        }
                    }
                }
                val sin = if (hyper) if (second) "asinh(" else "sinh(" else if (second) "asin(" else "sin("
                val cos = if (hyper) if (second) "acosh(" else "cosh(" else if (second) "acos(" else "cos("
                val tan = if (hyper) if (second) "atanh(" else "tanh(" else if (second) "atan(" else "tan("
                val rows = listOf(
                    listOf(sin.removeSuffix("("),cos.removeSuffix("("),tan.removeSuffix("("),if(second)"10^x" else "log",if(second)"e^x" else "ln"),
                    listOf("√","x²","xʸ","("," )".trim(), "DEL"),
                    listOf("7","8","9","÷","AC"),
                    listOf("4","5","6","×","−"),
                    listOf("1","2","3","+","!"),
                    listOf("0",".","π","%","=")
                )
                rows.forEach { row ->
                    Row(Modifier.weight(1f).fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        row.forEach { key ->
                            val isSci = key in listOf(sin.removeSuffix("("),cos.removeSuffix("("),tan.removeSuffix("("),"√","x²","xʸ","π")
                            val isAction = key in listOf("DEL","AC","=")
                            CalcKey(key, Modifier.weight(1f), if(isAction) Color(0xFF2563EB) else if(isSci) Sci else Key,
                                if(isSci) PaleBlue else Color.White) {
                                when(key) {
                                    "DEL" -> backspace()
                                    "AC" -> { expression=""; result="0"; preview=""; error=null }
                                    "=" -> evaluate()
                                    "sin","cos","tan" -> append(if(key=="sin") sin else if(key=="cos") cos else tan)
                                    "√" -> append("sqrt(")
                                    "x²" -> append("^2")
                                    "xʸ" -> append("^")
                                    "÷" -> append("/")
                                    "×" -> append("*")
                                    "−" -> append("-")
                                    "π" -> append("pi")
                                    "10^x" -> append("10^")
                                    "log" -> append("log(")
                                    "e^x" -> append("exp(")
                                    "ln" -> append("ln(")
                                    else -> append(key)
                                }
                            }
                        }
                    }
                }
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                    listOf("Ans","e","φ","mod","nCr(","nPr(","gcd(","lcm(","abs(","floor(","ceil(","round(","cbrt(","root(","log2(","logBase(").forEach { k ->
                        TextButton(onClick = { append(if(k=="Ans") "Ans" else if(k.endsWith("(")) k else k) }) { Text(k, fontSize=10.sp) }
                    }
                }
            }
        }
    }

    if (showHistory) {
        AlertDialog(onDismissRequest = { showHistory = false },
            title = { Text("Calculation History") },
            text = {
                Column(Modifier.heightIn(max=420.dp)) {
                    if (history.isEmpty()) Text("No calculations yet.", color=Color.LightGray)
                    else LazyColumn {
                        itemsIndexed(history) { index, item ->
                            Column(Modifier.fillMaxWidth().clickable {
                                expression = item.expression; result = item.result; updatePreview(); showHistory=false
                            }.padding(vertical=8.dp)) {
                                Text(item.expression, color=Color.White.copy(alpha=.8f))
                                Text("= ${item.result}", color=PaleBlue, fontSize=18.sp, fontWeight=FontWeight.Bold)
                            }
                            if (index != history.lastIndex) HorizontalDivider(color=Color.White.copy(alpha=.1f))
                        }
                    }
                }
            },
            confirmButton = { TextButton(onClick = { showHistory=false }) { Text("Close") } },
            dismissButton = { TextButton(onClick = { history.clear(); prefs.edit().remove("history").apply() }) { Text("Clear") } }
        )
    }
}

@Composable
private fun SmallKey(label: String, active: Boolean, modifier: Modifier = Modifier, onClick: () -> Unit) {
    Box(modifier.height(34.dp).clip(RoundedCornerShape(8.dp)).background(if(active) Color(0xFF2563EB) else Color(0xFF171C28))
        .clickable(onClick=onClick), contentAlignment=Alignment.Center) {
        Text(label, color=Color.White.copy(alpha=.88f), fontSize=11.sp, fontWeight=FontWeight.SemiBold)
    }
}

@Composable
private fun CalcKey(label: String, modifier: Modifier, bg: Color, fg: Color, onClick: () -> Unit) {
    Box(modifier.fillMaxHeight().clip(RoundedCornerShape(12.dp)).background(bg).clickable(onClick=onClick),
        contentAlignment=Alignment.Center) {
        Text(label, color=fg, fontSize=if(label.length>3) 13.sp else 19.sp, fontWeight=FontWeight.Medium)
    }
}

private fun callGemini(
    prompt: String, expression: String, result: String, unit: AngleUnit, model: String,
    image: ByteArray?, mime: String
): JSONObject {
    val payload = JSONObject()
        .put("prompt",prompt).put("currentExpression",expression).put("currentResult",result)
        .put("angleUnit",unit.name.lowercase(Locale.US)).put("aiModel",model)
    if (image != null) payload.put("imageBase64",android.util.Base64.encodeToString(image,android.util.Base64.NO_WRAP)).put("imageMimeType",mime)
    val connection = (URL(GEMINI_ENDPOINT).openConnection() as HttpURLConnection).apply {
        requestMethod="POST"; connectTimeout=20000; readTimeout=90000; doOutput=true
        setRequestProperty("Content-Type","application/json")
    }
    try {
        connection.outputStream.use { it.write(payload.toString().toByteArray(Charsets.UTF_8)) }
        val code = connection.responseCode
        val stream = if(code in 200..299) connection.inputStream else connection.errorStream
        val body = stream?.bufferedReader()?.use { it.readText() }.orEmpty()
        if(code !in 200..299) {
            val message = runCatching { JSONObject(body).optString("error") }.getOrNull()
            throw IllegalStateException(message?.takeIf { it.isNotBlank() } ?: "The AI service could not complete the request (HTTP $code).")
        }
        return JSONObject(body)
    } finally { connection.disconnect() }
}

@Composable
private fun GraphScreen(engine: ScientificMathEngine, onBack: () -> Unit) {
    var equation by remember { mutableStateOf("y = x^2") }
    var plotted by remember { mutableStateOf("x^2") }
    var error by remember { mutableStateOf<String?>(null) }
    Column(Modifier.fillMaxSize().background(Bg).padding(16.dp)) {
        Row(verticalAlignment=Alignment.CenterVertically) {
            TextButton(onClick=onBack) { Text("‹ Back") }
            Text("Graph Plotter", fontSize=20.sp, fontWeight=FontWeight.SemiBold)
        }
        Text("Enter a function of x", color=Color.White.copy(alpha=.75f), modifier=Modifier.padding(top=12.dp,bottom=6.dp))
        Row(verticalAlignment=Alignment.CenterVertically) {
            OutlinedTextField(equation, { equation=it }, modifier=Modifier.weight(1f), singleLine=true, placeholder={Text("e.g. y = x^2")})
            Spacer(Modifier.width(8.dp))
            Button(onClick={
                try {
                    val expr=equation.trim().replace(Regex("^(y|f\\s*\\(\\s*x\\s*\\))\\s*=" ,RegexOption.IGNORE_CASE),"")
                    require(expr.isNotBlank()) { "Enter an equation, for example y = x^2." }
                    require(Regex("\\bx\\b",RegexOption.IGNORE_CASE).containsMatchIn(expr)) { "The equation must contain the variable x." }
                    engine.evaluate(Regex("\\bx\\b",RegexOption.IGNORE_CASE).replace(expr,"(1)"),AngleUnit.RAD)
                    plotted=expr; error=null
                } catch(e:Exception) { error=e.message ?: "Could not understand this equation." }
            }) { Text("Plot") }
        }
        error?.let { Text(it,color=Color(0xFFFF8585),modifier=Modifier.padding(top=6.dp)) }
        Text("y = $plotted",color=PaleBlue,fontSize=16.sp,fontWeight=FontWeight.SemiBold,modifier=Modifier.padding(vertical=10.dp))
        Canvas(Modifier.weight(1f).fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(Panel)) {
            val left=38f; val right=size.width-12f; val top=16f; val bottom=size.height-28f
            val plotW=right-left; val plotH=bottom-top
            val samples=mutableListOf<Pair<Float,Float>?>()
            for(i in 0..800) {
                val x=-10.0+20.0*i/800.0
                val ex=Regex("\\bx\\b",RegexOption.IGNORE_CASE).replace(plotted,"(${x.toString()})")
                val y=runCatching { engine.evaluate(ex,AngleUnit.RAD) }.getOrNull()
                samples += if(y!=null && y.isFinite() && abs(y)<1e8) x.toFloat() to y.toFloat() else null
            }
            val ys=samples.filterNotNull().map { it.second }
            if(ys.isNotEmpty()) {
                var ymin=min(0f,ys.minOrNull()!!); var ymax=max(0f,ys.maxOrNull()!!)
                if(abs(ymax-ymin)<1e-8) { ymin-=1f; ymax+=1f }
                val pad=(ymax-ymin)*.08f; ymin-=pad; ymax+=pad
                fun px(x:Float)=left+(x+10f)/20f*plotW
                fun py(y:Float)=bottom-(y-ymin)/(ymax-ymin)*plotH
                val grid=Color.White.copy(alpha=.10f)
                for(x in -10..10) {
                    val xx=px(x.toFloat())
                    drawLine(if(x==0) Color.White.copy(alpha=.55f) else grid, androidx.compose.ui.geometry.Offset(xx,top), androidx.compose.ui.geometry.Offset(xx,bottom),1f)
                }
                for(i in 0..6) {
                    val yy=top+plotH*i/6
                    drawLine(if(i==3) Color.White.copy(alpha=.55f) else grid, androidx.compose.ui.geometry.Offset(left,yy), androidx.compose.ui.geometry.Offset(right,yy),1f)
                }
                val path=Path(); var drawing=false
                samples.forEach { p ->
                    if(p==null) { drawing=false } else {
                        val xx=px(p.first); val yy=py(p.second)
                        if(yy<top-plotH || yy>bottom+plotH) drawing=false
                        else if(!drawing) { path.moveTo(xx,yy); drawing=true } else path.lineTo(xx,yy)
                    }
                }
                drawPath(path,Blue,style=androidx.compose.ui.graphics.drawscope.Stroke(width=3f))
            }
        }
        Text("Showing x from -10 to 10. Use powers (^), brackets, and supported calculator functions.", color=Color.White.copy(alpha=.5f), fontSize=11.sp, textAlign=TextAlign.Center, modifier=Modifier.fillMaxWidth().padding(top=10.dp))
    }
}

private fun prepareImage(bytes: ByteArray): ByteArray {
    val source = BitmapFactory.decodeByteArray(bytes, 0, bytes.size) ?: return bytes
    val scaled = if (source.width > 1600) {
        val height = (source.height * (1600.0 / source.width)).roundToInt().coerceAtLeast(1)
        Bitmap.createScaledBitmap(source, 1600, height, true)
    } else source
    val output = ByteArrayOutputStream()
    scaled.compress(Bitmap.CompressFormat.JPEG, 75, output)
    if (scaled !== source) scaled.recycle()
    source.recycle()
    return output.toByteArray()
}
