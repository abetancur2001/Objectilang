module RunnerJson

import AST;
import BuildAST;
import IO;
import List;
import ParseTree;
import Parser;
import String;
import TypeChecker;
import lang::json::IO;


// Extraer los nombres de los objetos de Objectilang.
list[str] obtenerModulos(AST::Init programa) {
    switch (programa) {
        case AST::init(AST::objs(objetos, _), _):
            return [nombre | AST::obj(nombre, _, _) <- objetos];
    }

    return [];
}


// Construir la respuesta JSON que recibirá Kotlin.
str crearRespuesta(
    bool success,
    bool parseOk,
    bool typeCheckOk,
    list[str] typeErrors,
    list[str] modules,
    str error,
    str astFile
) {
    map[str, value] respuesta = (
        "success": success,
        "module": isEmpty(modules) ? "" : modules[0],
        "modules": modules,
        "parseOk": parseOk,
        "typeCheckOk": typeCheckOk,
        "semanticOk": typeCheckOk,
        "typeErrors": typeErrors,
        "semanticErrors": [],
        "output": [],
        "error": error,
        "codigoFormateado": "",
        "resumen": "Modulos encontrados: <intercalate(", ", modules)>",
        "astFile": astFile
    );

    return asJSON(respuesta, indent=2);
}


// Procesar un archivo Objectilang.
public str procesarArchivo(loc archivo) {

    // 1. Ejecutar el Parser.
    Tree arbol;

    try {
        arbol = Parser::parsearObjectilang(archivo);
    }
    catch ParseError(loc at): {
        return crearRespuesta(
            false, false, false, [], [],
            "Error de parsing en: <at>", ""
        );
    }
    catch e: {
        return crearRespuesta(
            false, false, false, [], [],
            "Error al ejecutar el Parser: <e>", ""
        );
    }


    // 2. Construir el AST.
    AST::Init programa;

    try {
        programa = BuildAST::buildAST(arbol);
    }
    catch e: {
        return crearRespuesta(
            false, true, false, [], [],
            "Error construyendo el AST: <e>", ""
        );
    }


    // 3. Verificar los tipos.
    set[str] erroresSet = {};

    try {
        erroresSet = TypeChecker::validarPrograma(arbol, programa);
    }
    catch e: {
        erroresSet = {"Error durante la verificacion de tipos: <e>"};
    }

    list[str] errores = [error | error <- erroresSet];

    bool typeCheckOk = erroresSet == {};


    // 4. Extraer los módulos.
    list[str] modulos = obtenerModulos(programa);


    // 5. Generar el JSON del AST.
    str rutaJson;

    if (String::endsWith(archivo.path, ".ol")) {
        rutaJson = String::replaceLast(
            archivo.path,
            ".ol",
            ".ast.json"
        );
    } else {
        rutaJson = archivo.path + ".ast.json";
    }

    loc destinoJson = String::toLocation(
        "<archivo.scheme>://<archivo.authority><rutaJson>"
    );

    try {
        str jsonAST = asJSON(
            programa,
            indent=2,
            explicitConstructorNames=true,
            explicitDataTypes=true
        );

        writeFile(destinoJson, jsonAST);
    }
    catch e: {
        return crearRespuesta(
            false,
            true,
            typeCheckOk,
            errores,
            modulos,
            "Error guardando el AST en JSON: <e>",
            ""
        );
    }


    // 6. Devolver el resultado.
    return crearRespuesta(
        typeCheckOk,
        true,
        typeCheckOk,
        errores,
        modulos,
        "",
        "<destinoJson>"
    );
}


// Punto de entrada para la aplicación Kotlin.
void main(list[str] args) {

    if (isEmpty(args)) {
        println(crearRespuesta(
            false, false, false, [], [],
            "No se recibio la ruta del archivo Objectilang.",
            ""
        ));

        return;
    }

    loc archivo = String::toLocation(args[0]);

    println(procesarArchivo(archivo));
}