package com.edtechsolutions.scivision_ai

import kotlin.math.*

enum class AngleUnit { DEG, RAD, GRAD }

class MathEvaluationException(message: String) : Exception(message)

class ScientificMathEngine {
    private data class Token(val type: Type, val value: String)
    private enum class Type { NUMBER, IDENT, OP, LPAREN, RPAREN, COMMA }

    private val constants = setOf("pi", "π", "e", "phi", "φ", "ans", "m")
    private val functions = setOf(
        "sin","cos","tan","csc","sec","cot","asin","acos","atan",
        "sinh","cosh","tanh","asinh","acosh","atanh","ln","log","log2",
        "exp","sqrt","√","cbrt","abs","floor","ceil","round","ncr","npr",
        "gcd","lcm","root","logbase"
    )

    fun evaluate(expression: String, angleUnit: AngleUnit = AngleUnit.DEG, ans: Double = 0.0, memory: Double = 0.0): Double {
        if (expression.isBlank()) throw MathEvaluationException("Empty expression")
        val raw = tokenize(expression)
        val tokens = implicitMultiply(raw)
        val parser = Parser(tokens, angleUnit, ans, memory)
        val result = parser.parse()
        if (!result.isFinite()) throw MathEvaluationException("Math error: undefined or infinite result")
        return clean(result)
    }

    fun format(value: Double): String {
        val v = clean(value)
        if (v == 0.0) return "0"
        val a = abs(v)
        if (a >= 1e12 || a < 1e-7) return String.format(java.util.Locale.US, "%.8e", v).replace(Regex("\\.?0+e"), "e")
        val raw = String.format(java.util.Locale.US, "%.10f", v).trimEnd('0').trimEnd('.')
        val parts = raw.split(".")
        val integer = parts[0]
        val grouped = integer.reversed().chunked(3).joinToString(",").reversed()
        return if (parts.size > 1) "$grouped.${parts[1]}" else grouped
    }

    private fun clean(v: Double): Double {
        if (abs(v) < 1e-12) return 0.0
        val rounded = round(v)
        return if (abs(v - rounded) < 1e-11) rounded else v
    }

    private fun tokenize(input: String): List<Token> {
        val s = input.replace("×","*").replace("÷","/").replace("−","-")
        val out = mutableListOf<Token>()
        var i = 0
        while (i < s.length) {
            val c = s[i]
            if (c.isWhitespace()) { i++; continue }
            if (c.isDigit() || c == '.') {
                val start = i
                var dot = c == '.'
                i++
                while (i < s.length && (s[i].isDigit() || (s[i] == '.' && !dot))) {
                    if (s[i] == '.') dot = true
                    i++
                }
                if (i < s.length && s[i] in "eE") {
                    var j = i + 1
                    if (j < s.length && s[j] in "+-") j++
                    if (j < s.length && s[j].isDigit()) {
                        i = j + 1
                        while (i < s.length && s[i].isDigit()) i++
                    }
                }
                val n = s.substring(start, i)
                if (n == ".") throw MathEvaluationException("Invalid decimal point \".\"")
                out += Token(Type.NUMBER, n); continue
            }
            if (c == 'π' || c == 'φ' || c == '√') {
                out += Token(Type.IDENT, c.toString()); i++; continue
            }
            if (c.isLetter() || c == '_') {
                val start = i++
                while (i < s.length && (s[i].isLetterOrDigit() || s[i] == '_')) i++
                val name = s.substring(start, i).lowercase()
                out += if (name == "mod") Token(Type.OP, name) else Token(Type.IDENT, name)
                continue
            }
            when (c) {
                '+','-','*','/','^','%','!' -> out += Token(Type.OP, c.toString())
                '(' -> out += Token(Type.LPAREN, "(")
                ')' -> out += Token(Type.RPAREN, ")")
                ',' -> out += Token(Type.COMMA, ",")
                else -> throw MathEvaluationException("Unexpected character: \"$c\"")
            }
            i++
        }
        return out
    }

    private fun implicitMultiply(tokens: List<Token>): List<Token> {
        val out = mutableListOf<Token>()
        for (t in tokens) {
            if (out.isNotEmpty()) {
                val p = out.last()
                val pCan = p.type == Type.NUMBER || p.type == Type.RPAREN ||
                    (p.type == Type.OP && p.value in setOf("!","%")) ||
                    (p.type == Type.IDENT && p.value in constants)
                val cCan = t.type == Type.NUMBER || t.type == Type.IDENT || t.type == Type.LPAREN
                val functionCall = p.type == Type.IDENT && p.value in functions && t.type == Type.LPAREN
                if (pCan && cCan && !functionCall) out += Token(Type.OP, "*")
            }
            out += t
        }
        return out
    }

    private inner class Parser(
        private val t: List<Token>, private val unit: AngleUnit,
        private val ans: Double, private val memory: Double
    ) {
        var pos = 0
        private val cur get() = t.getOrNull(pos)
        fun parse(): Double {
            val v = addSub()
            if (pos < t.size) throw MathEvaluationException("Unexpected token \"${t[pos].value}\"")
            return v
        }
        private fun addSub(): Double {
            var x = mulDiv()
            while (cur?.type == Type.OP && (cur?.value == "+" || cur?.value == "-")) {
                val op = t[pos++].value; val y = mulDiv()
                x = if (op == "+") x + y else x - y
            }
            return x
        }
        private fun mulDiv(): Double {
            var x = unary()
            while (cur?.type == Type.OP && (cur?.value == "*" || cur?.value == "/" || cur?.value == "mod")) {
                val op = t[pos++].value; val y = unary()
                x = when (op) {
                    "*" -> x * y
                    "/" -> { if (y == 0.0) throw MathEvaluationException("Division by zero"); x / y }
                    else -> { if (y == 0.0) throw MathEvaluationException("Modulo by zero"); x % y }
                }
            }
            return x
        }
        private fun unary(): Double {
            if (cur?.type == Type.OP && cur?.value in setOf("+","-")) {
                val op = t[pos++].value; val v = unary()
                return if (op == "-") -v else v
            }
            return power()
        }
        private fun power(): Double {
            val base = postfix()
            if (cur?.type == Type.OP && cur?.value == "^") {
                pos++
                val result = base.pow(unary())
                if (result.isNaN()) throw MathEvaluationException("Invalid power operation")
                return result
            }
            return base
        }
        private fun postfix(): Double {
            var v = primary()
            while (cur?.type == Type.OP && (cur?.value == "!" || cur?.value == "%")) {
                val op = t[pos++].value
                v = if (op == "!") factorial(v) else v / 100.0
            }
            return v
        }
        private fun primary(): Double {
            val tok = cur ?: throw MathEvaluationException("Unexpected end of expression")
            if (tok.type == Type.NUMBER) { pos++; return tok.value.toDouble() }
            if (tok.type == Type.LPAREN) {
                pos++; val v = addSub()
                if (cur?.type != Type.RPAREN) throw MathEvaluationException("Missing closing parenthesis ")\"")
                pos++; return v
            }
            if (tok.type == Type.IDENT) {
                pos++
                when (tok.value) {
                    "pi","π" -> return PI
                    "e" -> return E
                    "phi","φ" -> return (1 + sqrt(5.0)) / 2
                    "ans" -> return ans
                    "m" -> return memory
                }
                if (tok.value == "√" && cur?.type != Type.LPAREN) {
                    val x = unary()
                    if (x < 0) throw MathEvaluationException("Square root of negative number")
                    return sqrt(x)
                }
                if (cur?.type != Type.LPAREN) throw MathEvaluationException("Expected \"(\" after function \"${tok.value}\"")
                pos++
                val args = mutableListOf<Double>()
                if (cur?.type != Type.RPAREN) {
                    args += addSub()
                    while (cur?.type == Type.COMMA) { pos++; args += addSub() }
                }
                if (cur?.type != Type.RPAREN) throw MathEvaluationException("Missing ")\" in ${tok.value}(...)")
                pos++
                return fn(tok.value, args)
            }
            throw MathEvaluationException("Unexpected token \"${tok.value}\"")
        }
        private fun toRad(x: Double) = when(unit) { AngleUnit.DEG -> x*PI/180; AngleUnit.RAD -> x; AngleUnit.GRAD -> x*PI/200 }
        private fun fromRad(x: Double) = when(unit) { AngleUnit.DEG -> x*180/PI; AngleUnit.RAD -> x; AngleUnit.GRAD -> x*200/PI }
        private fun fn(n: String, a: List<Double>): Double {
            fun one(): Double { if (a.size != 1) throw MathEvaluationException("Function \"$n\" expects 1 argument(s), got ${a.size}"); return a[0] }
            fun two(): Pair<Double,Double> { if (a.size != 2) throw MathEvaluationException("Function \"$n\" expects 2 argument(s), got ${a.size}"); return a[0] to a[1] }
            return when(n) {
                "sin" -> sin(toRad(one())); "cos" -> cos(toRad(one()))
                "tan" -> { val r=toRad(one()); if(abs(cos(r))<1e-15) throw MathEvaluationException("tan is undefined at this angle"); tan(r) }
                "csc" -> { val v=sin(toRad(one())); if(abs(v)<1e-15) throw MathEvaluationException("csc is undefined at this angle"); 1/v }
                "sec" -> { val v=cos(toRad(one())); if(abs(v)<1e-15) throw MathEvaluationException("sec is undefined at this angle"); 1/v }
                "cot" -> { val v=tan(toRad(one())); if(abs(v)<1e-15) throw MathEvaluationException("cot is undefined at this angle"); 1/v }
                "asin" -> { val x=one(); if(x !in -1.0..1.0) throw MathEvaluationException("asin domain is [-1, 1]"); fromRad(asin(x)) }
                "acos" -> { val x=one(); if(x !in -1.0..1.0) throw MathEvaluationException("acos domain is [-1, 1]"); fromRad(acos(x)) }
                "atan" -> fromRad(atan(one()))
                "sinh" -> sinh(one()); "cosh" -> cosh(one()); "tanh" -> tanh(one())
                "asinh" -> { val x=one(); ln(x+sqrt(x*x+1)) }
                "acosh" -> { val x=one(); if(x<1) throw MathEvaluationException("acosh domain is x >= 1"); ln(x+sqrt(x*x-1)) }
                "atanh" -> { val x=one(); if(x<=-1 || x>=1) throw MathEvaluationException("atanh domain is (-1, 1)"); 0.5*ln((1+x)/(1-x)) }
                "ln" -> { val x=one(); if(x<=0) throw MathEvaluationException("ln domain is x > 0"); ln(x) }
                "log" -> { val x=one(); if(x<=0) throw MathEvaluationException("log domain is x > 0"); log10(x) }
                "log2" -> { val x=one(); if(x<=0) throw MathEvaluationException("log2 domain is x > 0"); ln(x)/ln(2.0) }
                "logbase" -> { val (b,x)=two(); if(b<=0 || b==1.0 || x<=0) throw MathEvaluationException("Invalid base or argument for logBase"); ln(x)/ln(b) }
                "exp" -> exp(one())
                "sqrt","√" -> { val x=one(); if(x<0) throw MathEvaluationException("Square root of negative number"); sqrt(x) }
                "cbrt" -> cbrt(one())
                "root" -> { val (n,x)=two(); if(n==0.0) throw MathEvaluationException("0th root is undefined"); x.pow(1/n) }
                "abs" -> abs(one()); "floor" -> floor(one()); "ceil" -> ceil(one()); "round" -> round(one())
                "ncr" -> { val (n0,r0)=two(); val n=n0.roundToInt(); val r=r0.roundToInt(); if(n<0 || r<0 || r>n) throw MathEvaluationException("nCr requires 0 <= r <= n"); var z=1.0; for(i in 1..min(r,n-r)) z=z*(n-min(r,n-r)+i)/i; round(z) }
                "npr" -> { val (n0,r0)=two(); val n=n0.roundToInt(); val r=r0.roundToInt(); if(n<0 || r<0 || r>n) throw MathEvaluationException("nPr requires 0 <= r <= n"); var z=1.0; for(i in 0 until r) z*=n-i; z }
                "gcd" -> { val (x,y)=two(); gcd(x.roundToInt(),y.roundToInt()).toDouble() }
                "lcm" -> { val (x,y)=two(); val aa=abs(x.roundToInt()); val bb=abs(y.roundToInt()); if(aa==0 || bb==0) 0.0 else (aa.toLong()*bb/gcd(aa,bb)).toDouble() }
                else -> throw MathEvaluationException("Unknown function \"$n\"")
            }
        }
        private fun factorial(v: Double): Double {
            if(v<0 || abs(v-round(v))>1e-9) throw MathEvaluationException("Factorial requires a non-negative integer")
            val n=v.roundToInt(); if(n>170) throw MathEvaluationException("Factorial overflow (max 170!)")
            var r=1.0; for(i in 2..n) r*=i; return r
        }
        private fun gcd(a0: Int,b0: Int): Int { var a=abs(a0); var b=abs(b0); while(b!=0){val t=b;b=a%b;a=t}; return a }
    }
}
