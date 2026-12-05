module CodeGenerator

import AST;
import List;
import String;

public str generarCodigoKotlin(AST::Init programa) {
    switch (programa) {
        case AST::init(
            AST::objs(objetos, metodos),
            AST::main(AST::instructions(instrucciones))
        ): {
            list[str] clases = [];
            set[str] nombresObjetos = {};

            for (AST::Obj objeto <- objetos) {
                switch (objeto) {
                    case AST::obj(nombre, _, _):
                        nombresObjetos += {nombre};
                }
            }

            for (AST::Obj objeto <- objetos) {
                clases += [generarClase(objeto, metodos, nombresObjetos)];
            }

            str codigoClases = intercalate("\n\n", clases);
            str codigoMain = generarMain(instrucciones, nombresObjetos);

            return "import kotlin.math.pow\n\n"
                + codigoClases
                + "\n\n"
                + codigoMain
                + "\n";
        }
    }

    return "// No fue posible generar el programa Objectilang.";
}

str generarClase(AST::Obj objeto, list[AST::Metho] metodos, set[str] nombresObjetos) {
    switch (objeto) {
        case AST::obj(nombre, padres, cosas): {
            set[str] genericos = nombresGenericos(cosas);
            str parametrosTipo = declaracionGenericos(cosas);
            str parametros = parametrosConstructor(cosas, genericos);
            str padre = nombrePadre(padres);

            str cabecera = "open class " + nombre + parametrosTipo + "(" + parametros + ")";

            if (padre != "") {
                cabecera += " : <padre>()";
                cabecera = String::replaceAll(cabecera, "<padre>", padre);
            }

            list[str] metodosClase = [];
            for (AST::Metho metodo <- metodos) {
                switch (metodo) {
                    case AST::metho(objetoMetodo, _, _, _, _): {
                        if (objetoMetodo == nombre) {
                            metodosClase += [generarMetodo(metodo, genericos, nombresObjetos)];
                        }
                    }
                }
            }

            if (metodosClase == []) {
                return cabecera + " {\n}";
            }

            return cabecera
                + " {\n"
                + indentarKotlin(intercalate("\n\n", metodosClase))
                + "\n}";
        }
    }

    return "";
}

str nombrePadre(list[AST::Ext] padres) {
    for (AST::Ext padre <- padres) {
        switch (padre) {
            case AST::ext(nombre):
                return nombre;
        }
    }
    return "";
}

set[str] nombresGenericos(list[AST::Thing] cosas) {
    set[str] resultado = {};

    for (AST::Thing cosa <- cosas) {
        switch (cosa) {
            case AST::thing(variancia, _): {
                switch (variancia) {
                    case AST::variance(_, primero, restantes): {
                        resultado += {primero};
                        for (tuple[AST::Mod, str] parametro <- restantes) {
                            resultado += {parametro[1]};
                        }
                    }
                }
            }
        }
    }

    return resultado;
}

str declaracionGenericos(list[AST::Thing] cosas) {
    list[str] parametros = [];

    for (AST::Thing cosa <- cosas) {
        switch (cosa) {
            case AST::thing(variancia, _): {
                switch (variancia) {
                    case AST::variance(modificador, primerGenerico, restantes): {
                        parametros += [
                            modificadorKotlin(modificador) + primerGenerico
                        ];

                        for (tuple[AST::Mod, str] parametro <- restantes) {
                            parametros += [
                                modificadorKotlin(parametro[0]) + parametro[1]
                            ];
                        }
                    }
                }
            }
        }
    }

    if (parametros == []) {
        return "";
    }

    return "\<" + intercalate(", ", parametros) + "\>";
}

str modificadorKotlin(AST::Mod modificador) {
    switch (modificador) {
        case AST::covariant(): return "out ";
        case AST::contravariant(): return "in ";
        case AST::none(): return "";
    }
    return "";
}

str parametrosConstructor(list[AST::Thing] cosas, set[str] genericos) {
    list[str] parametros = [];

    for (AST::Thing cosa <- cosas) {
        switch (cosa) {
            case AST::thing(_, constructores): {
                for (AST::ConsOp constructor <- constructores) {
                    switch (constructor) {
                        case AST::consOp(primerNombre, primerTipo, restantes): {
                            str tipoPrimero = tipoKotlin(primerTipo, genericos);

                            str parametroPrimero = "val " + primerNombre + ": "
                                + tipoPrimero + " = " + valorPorDefecto(primerTipo);

                            parametros += [parametroPrimero];

                            for (tuple[str, AST::Type] atributo <- restantes) {
                                str nombreAtributo = atributo[0];
                                AST::Type tipoAtributo = atributo[1];

                                str parametro = "val " + nombreAtributo + ": "
                                    + tipoKotlin(tipoAtributo, genericos)
                                    + " = " + valorPorDefecto(tipoAtributo);

                                parametros += [parametro];
                            }
                        }
                    }
                }
            }
        }
    }

    return intercalate(", ", parametros);
}

str valorPorDefecto(AST::Type tipo) {
    switch (tipo) {
        case AST::basic(AST::integer()): {
            return "0";
        }

        case AST::basic(AST::boolean()): {
            return "false";
        }

        case AST::basic(AST::string()): {
            return "\"\"";
        }

        case AST::basic(AST::char()): {
            return "\' \'";
        }

        case AST::named(_, _): {
            return "TODO(\"Objectilang value not initialized\")";
        }
    }

    return "TODO(\"Objectilang value not initialized\")";
}

str tipoKotlin(AST::Type tipo, set[str] genericos) {
    switch (tipo) {
        case AST::basic(AST::integer()): return "Int";
        case AST::basic(AST::boolean()): return "Boolean";
        case AST::basic(AST::string()): return "String";
        case AST::basic(AST::char()): return "Char";
        case AST::named(nombre, argumentos): {
            str base = nombre;
            if (nombre in genericos) {
                base = "@UnsafeVariance <nombre>";
                base = String::replaceAll(base, "<nombre>", nombre);
            }

            list[str] tipos = extraerTiposKotlin(argumentos, genericos);
            if (tipos != []) {
                base += "\<" + intercalate(", ", tipos) + "\>";
            }
            return base;
        }
    }
    return "Any?";
}

list[str] extraerTiposKotlin(
    list[AST::TypeArguments] grupos,
    set[str] genericos
) {
    list[str] resultado = [];

    for (AST::TypeArguments grupo <- grupos) {
        switch (grupo) {
            case AST::typeArgs(primero, restantes): {
                resultado += [tipoKotlin(primero, genericos)];

                for (AST::Type tipo <- restantes) {
                    resultado += [tipoKotlin(tipo, genericos)];
                }
            }
        }
    }

    return resultado;
}

str generarMetodo(AST::Metho metodo, set[str] genericos, set[str] objetos) {
    switch (metodo) {
        case AST::metho(_, nombre, gruposParametros, retorno, bloques): {
            list[AST::Parameter] parametros = extraerParametros(gruposParametros);
            list[str] parametrosKotlin = [];

            for (AST::Parameter parametro <- parametros) {
                switch (parametro) {
                    case AST::parameter(nombreParametro, tipo):
                        parametrosKotlin += [nombreParametro + ": " + tipoKotlin(tipo, genericos)];
                }
            }

            str firma = "open fun " + nombre + "(" + intercalate(", ", parametrosKotlin)
                + "): " + tipoKotlin(retorno, genericos);

            if (bloques == []) {
                return firma + " {\n    throw NotImplementedError(\"Method "
                    + nombre + " has no body\")\n}";
            }

            str cuerpo = cuerpoMetodo(bloques, genericos, objetos, 1);
            return firma + " {\n" + cuerpo + "\n}";
        }
    }
    return "";
}

list[AST::Parameter] extraerParametros(list[AST::Parameters] grupos) {
    list[AST::Parameter] resultado = [];
    for (AST::Parameters grupo <- grupos) {
        switch (grupo) {
            case AST::parameters(primero, restantes):
                resultado += [primero] + restantes;
        }
    }
    return resultado;
}

list[AST::Instruction] extraerInstrucciones(list[AST::Instructions] bloques) {
    list[AST::Instruction] resultado = [];
    for (AST::Instructions bloque <- bloques) {
        switch (bloque) {
            case AST::instructions(instrucciones):
                resultado += instrucciones;
        }
    }
    return resultado;
}

int contarInstrucciones(list[AST::Instruction] instrucciones) {
    int total = 0;
    for (AST::Instruction instruccion <- instrucciones) {
        total = total + 1;
    }
    return total;
}

str cuerpoMetodo(list[AST::Instructions] bloques, set[str] genericos, set[str] objetos, int nivel) {
    list[AST::Instruction] instrucciones = extraerInstrucciones(bloques);
    if (instrucciones == []) return espacios(nivel) + "throw NotImplementedError(\"Empty method body\")";

    list[str] lineas = [];
    int indice = 0;
    int total = contarInstrucciones(instrucciones);
    while (indice < total) {
        if (indice == total - 1) {
            lineas += [generarRetorno(instrucciones[indice], genericos, objetos, nivel)];
        } else {
            lineas += [generarInstruccion(instrucciones[indice], genericos, objetos, nivel)];
        }
        indice = indice + 1;
    }
    return intercalate("\n", lineas);
}

str generarMain(list[AST::Instruction] instrucciones, set[str] objetos) {
    str cuerpo = generarInstrucciones(instrucciones, {}, objetos, 1);
    if (cuerpo == "") return "fun main() {\n}";
    return "fun main() {\n" + cuerpo + "\n}";
}

str generarInstrucciones(list[AST::Instruction] instrucciones, set[str] genericos, set[str] objetos, int nivel) {
    list[str] lineas = [];
    for (AST::Instruction instruccion <- instrucciones) {
        lineas += [generarInstruccion(instruccion, genericos, objetos, nivel)];
    }
    return intercalate("\n", lineas);
}

str generarInstruccion(AST::Instruction instruccion, set[str] genericos, set[str] objetos, int nivel) {
    str prefijo = espacios(nivel);

    switch (instruccion) {
        case AST::declarationInstruction(AST::declaration(clase, nombre, anotaciones, valor)): {
            str claseK = "val";
            if (clase == AST::varDecl()) claseK = "var";
            str anotacion = "";
            if (anotaciones != []) {
                anotacion = ": " + tipoKotlin(anotaciones[0], genericos);
            }
            return prefijo + claseK + " " + nombre + anotacion + " = "
                + generarExpresion(valor, genericos, objetos);
        }

        case AST::assignmentInstruction(AST::assignment(nombre, valor)):
            return prefijo + nombre + " = " + generarExpresion(valor, genericos, objetos);

        case AST::methodCallInstruction(llamada):
            return prefijo + generarLlamada(llamada, genericos, objetos);

        case AST::printInstruction(AST::print(clase, expresion)): {
            str funcion = "println";
            if (clase == AST::printKind()) funcion = "print";
            return prefijo + funcion + "(" + generarExpresion(expresion, genericos, objetos) + ")";
        }

        case AST::ifInstruction(AST::ifExpr(condicion, entonces, sino)):
            return prefijo + "if (" + generarExpresion(condicion, genericos, objetos) + ") {\n"
                + espacios(nivel + 1) + generarExpresion(entonces, genericos, objetos) + "\n"
                + prefijo + "} else {\n"
                + espacios(nivel + 1) + generarExpresion(sino, genericos, objetos) + "\n"
                + prefijo + "}";

        case AST::forInstruction(AST::forLoop(clave, valor, coleccion, cuerpo)):
            return generarFor(clave, valor, coleccion, cuerpo, genericos, objetos, nivel);

        case AST::newInstruction(creacion):
            return prefijo + generarNuevaInstancia(creacion, genericos, objetos);
    }

    return prefijo + "// Instruction not supported";
}

str generarRetorno(AST::Instruction instruccion, set[str] genericos, set[str] objetos, int nivel) {
    str prefijo = espacios(nivel);

    switch (instruccion) {
        case AST::declarationInstruction(AST::declaration(clase, nombre, anotaciones, valor)):
            return generarInstruccion(instruccion, genericos, objetos, nivel)
                + "\n" + prefijo + "return " + nombre;

        case AST::assignmentInstruction(AST::assignment(nombre, valor)):
            return generarInstruccion(instruccion, genericos, objetos, nivel)
                + "\n" + prefijo + "return " + nombre;

        case AST::methodCallInstruction(llamada):
            return prefijo + "return " + generarLlamada(llamada, genericos, objetos);

        case AST::printInstruction(AST::print(clase, expresion)): {
            str funcion = "println";
            if (clase == AST::printKind()) funcion = "print";
            str codigo = prefijo + funcion + "(" + generarExpresion(expresion, genericos, objetos) + ")";
            return codigo + "\n" + prefijo + "return " + generarExpresion(expresion, genericos, objetos);
        }

        case AST::ifInstruction(AST::ifExpr(condicion, entonces, sino)):
            return prefijo + "return if (" + generarExpresion(condicion, genericos, objetos) + ") "
                + generarExpresion(entonces, genericos, objetos)
                + " else " + generarExpresion(sino, genericos, objetos);

        case AST::forInstruction(AST::forLoop(clave, valor, coleccion, cuerpo)):
            return generarFor(clave, valor, coleccion, cuerpo, genericos, objetos, nivel)
                + "\n" + prefijo + "return TODO(\"The result of a for loop is not represented as a value\")";

        case AST::newInstruction(creacion):
            return prefijo + "return " + generarNuevaInstancia(creacion, genericos, objetos);
    }

    return generarInstruccion(instruccion, genericos, objetos, nivel);
}

str generarFor(
    str clave,
    str valor,
    AST::Expression coleccion,
    AST::Instruction cuerpo,
    set[str] genericos,
    set[str] objetos,
    int nivel
) {
    str prefijoFor = espacios(nivel);
    str prefijoIf = espacios(nivel + 1);
    str prefijoCuerpo = espacios(nivel + 2);

    // Objectilang representa los pares como texto: "clave:valor,clave:valor".
    // Este recorrido reproduce la semántica del intérprete de la entrega 3:
    // separa por comas, luego por dos puntos, y omite entradas incompletas.
    // Los nombres internos comienzan por "__", algo que la gramática Word
    // no permite, para evitar colisiones con identificadores del usuario.
    return prefijoFor
        + "for (__ol_pair in ("
        + generarExpresion(coleccion, genericos, objetos)
        + ").toString().split(\",\")) {\n"

        + prefijoIf
        + "val __ol_parts = __ol_pair.split(\":\")\n"

        + prefijoIf
        + "if (__ol_parts.size \>= 2) {\n"

        + prefijoCuerpo
        + "val " + clave + " = __ol_parts[0].trim()\n"

        + prefijoCuerpo
        + "val " + valor + " = __ol_parts[1].trim()\n"

        + generarInstruccion(cuerpo, genericos, objetos, nivel + 2)
        + "\n"
        + prefijoIf + "}\n"
        + prefijoFor + "}";
}

str generarExpresion(AST::Expression expresion, set[str] genericos, set[str] objetos) {
    switch (expresion) {
        case AST::literalExpr(literal):
            return generarLiteral(literal);

        case AST::variableExpr(nombre):
            return nombre;

        case AST::newExpression(creacion):
            return generarNuevaInstancia(creacion, genericos, objetos);

        case AST::methodCallExpr(llamada):
            return generarLlamada(llamada, genericos, objetos);

        case AST::paren(interna):
            return "(" + generarExpresion(interna, genericos, objetos) + ")";

        case AST::fieldAccess(objeto, campo): {
            str nombreCampo = campo;
            if (campo == "getClass") nombreCampo = "javaClass";
            if (campo == "getSimpleName") nombreCampo = "simpleName";
            return generarExpresion(objeto, genericos, objetos) + "." + nombreCampo;
        }

        case AST::neg(argumento): {
            str operador = "-";
            if (esExpresionBooleana(argumento)) operador = "!";
            return operador + "(" + generarExpresion(argumento, genericos, objetos) + ")";
        }

        case AST::pow(lhs, rhs):
            return "(" + generarExpresion(lhs, genericos, objetos) + ").toDouble().pow("
                + "(" + generarExpresion(rhs, genericos, objetos) + ").toDouble()).toInt()";

        case AST::mul(lhs, rhs): return expresionBinaria(lhs, "*", rhs, genericos, objetos);
        case AST::div(lhs, rhs): return expresionBinaria(lhs, "/", rhs, genericos, objetos);
        case AST::modulo(lhs, rhs): return expresionBinaria(lhs, "%", rhs, genericos, objetos);
        case AST::add(lhs, rhs): return expresionBinaria(lhs, "+", rhs, genericos, objetos);
        case AST::sub(lhs, rhs): return expresionBinaria(lhs, "-", rhs, genericos, objetos);
        case AST::lt(lhs, rhs): return expresionBinaria(lhs, "\<", rhs, genericos, objetos);
        case AST::gt(lhs, rhs): return expresionBinaria(lhs, "\>", rhs, genericos, objetos);
        case AST::le(lhs, rhs): return expresionBinaria(lhs, "\<=", rhs, genericos, objetos);
        case AST::ge(lhs, rhs): return expresionBinaria(lhs, "\>=", rhs, genericos, objetos);
        case AST::ne(lhs, rhs): return expresionBinaria(lhs, "!=", rhs, genericos, objetos);
        case AST::eq(lhs, rhs): return expresionBinaria(lhs, "==", rhs, genericos, objetos);
        case AST::andOp(lhs, rhs): return expresionBinaria(lhs, "&&", rhs, genericos, objetos);
        case AST::orOp(lhs, rhs): return expresionBinaria(lhs, "||", rhs, genericos, objetos);

        case AST::arrow(lhs, rhs):
            return "(!(" + generarExpresion(lhs, genericos, objetos) + ") || ("
                + generarExpresion(rhs, genericos, objetos) + "))";

        case AST::implies(lhs, rhs):
            return "(!(" + generarExpresion(lhs, genericos, objetos) + ") || ("
                + generarExpresion(rhs, genericos, objetos) + "))";

        case AST::inOp(lhs, rhs):
            return "(" + generarExpresion(rhs, genericos, objetos) + ").toString().contains("
                + generarExpresion(lhs, genericos, objetos) + ".toString())";

        case AST::conditionalExpr(cond, thenExpr, elseExpr):
            return "(if (" + generarExpresion(cond, genericos, objetos) + ") "
                + generarExpresion(thenExpr, genericos, objetos)
                + " else " + generarExpresion(elseExpr, genericos, objetos) + ")";
    }

    return "TODO(\"Unsupported Objectilang expression\")";
}

str expresionBinaria(AST::Expression lhs, str operador, AST::Expression rhs, set[str] genericos, set[str] objetos) {
    return "(" + generarExpresion(lhs, genericos, objetos) + " " + operador + " "
        + generarExpresion(rhs, genericos, objetos) + ")";
}

bool esExpresionBooleana(AST::Expression expresion) {
    switch (expresion) {
        case AST::literalExpr(AST::boolLit(_)): return true;
        case AST::lt(_, _): return true;
        case AST::gt(_, _): return true;
        case AST::le(_, _): return true;
        case AST::ge(_, _): return true;
        case AST::ne(_, _): return true;
        case AST::eq(_, _): return true;
        case AST::andOp(_, _): return true;
        case AST::orOp(_, _): return true;
        case AST::arrow(_, _): return true;
        case AST::implies(_, _): return true;
        case AST::inOp(_, _): return true;
        case AST::paren(interna): return esExpresionBooleana(interna);
    }
    return false;
}

str generarLiteral(AST::Literal literal) {
    switch (literal) {
        case AST::intLit(valor): return valor;
        case AST::boolLit(AST::trueLit()): return "true";
        case AST::boolLit(AST::falseLit()): return "false";
        case AST::charLit(valor): return valor;
        case AST::strLit(valor): {
            str texto = valor;
            if (String::startsWith(texto, "\"") && String::endsWith(texto, "\"")) {
                texto = String::substring(texto, 1, String::size(texto) - 1);
            }
            texto = String::replaceAll(texto, ".getClass.getSimpleName", ".javaClass.simpleName");
            texto = String::replaceAll(texto, ".getClass", ".javaClass");
            return "\"" + texto + "\"";
        }
    }
    return "null";
}

str generarLlamada(AST::MethodCall llamada, set[str] genericos, set[str] objetos) {
    switch (llamada) {
        case AST::methodCall(receptor, nombre, gruposArgumentos): {
            str destino = receptor;
            if (receptor in objetos) destino = receptor + "()";
            list[str] argumentos = extraerArgumentos(gruposArgumentos, genericos, objetos);
            return destino + "." + nombre + "(" + intercalate(", ", argumentos) + ")";
        }
    }
    return "TODO(\"Unsupported method call\")";
}

list[str] extraerArgumentos(list[AST::Arguments] grupos, set[str] genericos, set[str] objetos) {
    list[str] resultado = [];
    for (AST::Arguments grupo <- grupos) {
        switch (grupo) {
            case AST::arguments(primero, restantes): {
                resultado += [generarExpresion(primero, genericos, objetos)];
                for (AST::Expression expresion <- restantes) {
                    resultado += [generarExpresion(expresion, genericos, objetos)];
                }
            }
        }
    }
    return resultado;
}

str generarNuevaInstancia(AST::NewExpression creacion, set[str] genericos, set[str] objetos) {
    switch (creacion) {
        case AST::newExpr(nombre, argumentosTipo, constructores, bloquesOverride): {
            list[str] tipos = extraerTiposKotlin(argumentosTipo, genericos);
            str tipoCompleto = nombre;
            if (tipos != []) tipoCompleto += "\<" + intercalate(", ", tipos) + "\>";

            list[str] argumentos = [];
            for (AST::ConstructorArg constructor <- constructores) {
                switch (constructor) {
                    case AST::consArg(grupos):
                        argumentos += extraerArgumentos(grupos, genericos, objetos);
                }
            }

            str instancia = tipoCompleto + "(" + intercalate(", ", argumentos) + ")";
            list[AST::Override] sobrescrituras = extraerOverrides(bloquesOverride);

            if (sobrescrituras == []) return instancia;

            list[str] metodosOverride = [];
            for (AST::Override sobrescritura <- sobrescrituras) {
                metodosOverride += [generarOverride(sobrescritura, genericos, objetos)];
            }

            return "object : " + instancia + " {\n"
                + indentarKotlin(intercalate("\n\n", metodosOverride))
                + "\n}";
        }
    }
    return "TODO(\"Unsupported object creation\")";
}

list[AST::Override] extraerOverrides(list[AST::OverrideBlock] bloques) {
    list[AST::Override] resultado = [];
    for (AST::OverrideBlock bloque <- bloques) {
        switch (bloque) {
            case AST::overrideBlock(sobrescrituras):
                resultado += sobrescrituras;
        }
    }
    return resultado;
}

str generarOverride(AST::Override sobrescritura, set[str] genericos, set[str] objetos) {
    switch (sobrescritura) {
        case AST::overrideDef(nombre, gruposParametros, retorno, cuerpo): {
            list[str] parametros = [];
            for (AST::Parameter parametro <- extraerParametros(gruposParametros)) {
                switch (parametro) {
                    case AST::parameter(nombreParametro, tipo):
                        parametros += [nombreParametro + ": " + tipoKotlin(tipo, genericos)];
                }
            }

            str firma = "override fun " + nombre + "(" + intercalate(", ", parametros)
                + "): " + tipoKotlin(retorno, genericos);
            str cuerpoCodigo = cuerpoMetodo([cuerpo], genericos, objetos, 1);
            return firma + " {\n" + cuerpoCodigo + "\n}";
        }
    }
    return "";
}

str espacios(int nivel) {
    str resultado = "";
    int indice = 0;
    while (indice < nivel) {
        resultado += "    ";
        indice = indice + 1;
    }
    return resultado;
}

str indentarKotlin(str contenido) {
    return "    " + String::replaceAll(contenido, "\n", "\n    ");
}
