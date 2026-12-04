module Main

import AST;
import BuildAST;
import CodeGenerator;
import IO;
import Parser;
import ParseTree;
import String;
import TypeChecker;

public bool generarArchivoKotlin(loc archivo, loc destino) {
    println("=== PROCESANDO OBJECTILANG ===");

    Tree arbol = Parser::parsearObjectilang(archivo);
    AST::Init programa = BuildAST::buildAST(arbol);

    set[str] errores = TypeChecker::validarPrograma(arbol, programa);

    if (errores != {}) {
        println("=== ERRORES DE VALIDACION ===");
        for (str error <- errores) {
            println("ERROR: <error>");
        }
        println("No se genero codigo Kotlin porque el programa contiene errores.");
        return false;
    }

    str codigo = CodeGenerator::generarCodigoKotlin(programa);
    writeFile(destino, codigo);

    println("Validacion completada correctamente.");
    println("Codigo Kotlin generado en: <destino>");
    return true;
}

public bool ejecutar(loc archivo) {
    str ruta = archivo.path;
    str salida = ruta;

    if (String::endsWith(ruta, ".ol")) {
        salida = String::replaceLast(ruta, ".ol", ".kt");
    } else {
        salida = ruta + ".kt";
    }

    loc destino = String::toLocation("<archivo.scheme>://<archivo.authority><salida>");
    return generarArchivoKotlin(archivo, destino);
}
