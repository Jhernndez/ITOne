import 'package:flutter_test/flutter_test.dart';
import 'package:itone/features/automations/api_block_config.dart';
import 'package:itone/features/automations/openapi_document.dart';

void main() {
  test('rows keep variable, fixed, typed and combined values', () {
    final fields = parseApiFields(
      '{"cedula":"{{cedula}}","origen":"bot","edad":30,"activo":true,'
      '"nota":"Paciente {{contact_name}} - {{cedula}}"}',
    );
    expect(fields.map((f) => f.mode), [
      ApiValueMode.variable,
      ApiValueMode.fixed,
      ApiValueMode.fixed,
      ApiValueMode.fixed,
      ApiValueMode.combined,
    ]);
    expect(
      encodeApiFields(fields),
      '{"cedula":"{{cedula}}","origen":"bot","edad":30,"activo":true,'
      '"nota":"Paciente {{contact_name}} - {{cedula}}"}',
    );
    expect(
      () => parseApiFields('{"filtro":{"a":1}}'),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => encodeApiFields([ApiField(name: 'a'), ApiField(name: 'a')]),
      throwsA(isA<FormatException>()),
    );
    expect(
      renderTestValue({'q': 'Hola {{cedula}}', 'n': 2}, {'cedula': '123'}),
      {'q': 'Hola 123', 'n': 2},
    );
    expect(
      () => renderTestValue('{{cedula}}', {}),
      throwsA(isA<FormatException>()),
    );
  });

  test('output_map validates names and paths; absent values become empty', () {
    expect(parseOutputMap('{"paciente_nombres":"body.0.nombres"}'), {
      'paciente_nombres': 'body.0.nombres',
    });
    for (final bad in [
      '{"1x":"body.a"}',
      '{"a":"body.__proto__"}',
      '{"a":"body a"}',
      '[]',
      '{',
    ]) {
      expect(() => parseOutputMap(bad), throwsA(isA<FormatException>()));
    }
    final result = {
      'body': [
        {'nombres': 'Ana', 'eps': null},
      ],
    };
    expect(optionalValueAt(result, 'body.0.nombres'), 'Ana');
    expect(optionalValueAt(result, 'body.0.eps'), '');
    expect(optionalValueAt(result, 'body.1.nombres'), '');
    expect(optionalValueAt({'body': []}, 'body.0.nombres'), '');
    expect(
      suggestVariableName('body.0.nombres', 'paciente'),
      'paciente_nombres',
    );
  });

  test('explorer merges observed and documented fields, lists and nulls', () {
    final observed = observedResponseFields([
      {'nombres': 'Ana', 'eps': null, 'mal-nombre': 'x'},
    ]);
    expect(observed.first.type, 'lista');
    expect(observed.first.length, 1);
    final eps = observed.firstWhere((f) => f.path == 'body.0.eps');
    expect(eps.type, 'nulo');
    expect(
      observed.firstWhere((f) => f.label == 'mal-nombre').selectable,
      isFalse,
    );
    final document = OpenApiDocument.parse('''
openapi: 3.0.3
info: {title: Pacientes, version: "1"}
paths:
  /pacientes:
    get:
      responses:
        "200":
          content:
            application/json:
              schema:
                type: array
                items:
                  type: object
                  properties:
                    nombres: {type: string}
                    apellidos: {type: string}
''');
    final merged = mergeResponseFields(
      observed,
      document.operations.single.responseFields,
    );
    expect(
      merged.firstWhere((f) => f.path == 'body.0.nombres').origin,
      FieldOrigin.both,
    );
    expect(
      merged.firstWhere((f) => f.path == 'body.0.apellidos').origin,
      FieldOrigin.documented,
    );
    expect(
      merged.indexWhere((f) => f.path == 'body.0.apellidos'),
      greaterThan(merged.indexWhere((f) => f.path == 'body.0')),
    );
    final empty = observedResponseFields([]);
    expect(empty.single.length, 0);
  });

  test(
    'OpenAPI 3 YAML exposes operations, typed parameters and auth support',
    () {
      final document = OpenApiDocument.parse(r'''
openapi: 3.0.3
info: {title: Clínica, version: "2.1"}
servers: [{url: "https://api.example.com/v1"}]
components:
  securitySchemes:
    clave: {type: apiKey, in: header, name: X-API-Key}
    url: {type: apiKey, in: query, name: key}
    oauth: {type: oauth2, flows: {}}
  schemas:
    Paciente:
      type: object
      properties:
        nombres: {type: string, description: Nombres}
        eps: {type: string}
  parameters:
    Cedula: {name: cedula, in: query, required: true, schema: {type: string}}
security: [{clave: []}]
paths:
  /pacientes:
    get:
      summary: Consultar paciente
      description: Busca por cédula
      parameters: [{$ref: "#/components/parameters/Cedula"}]
      responses:
        "200":
          content:
            application/json:
              schema: {$ref: "#/components/schemas/Paciente"}
    post:
      operationId: crearPaciente
      requestBody:
        content:
          application/json:
            schema:
              type: object
              required: [cedula]
              properties:
                cedula: {type: string}
                edad: {type: integer}
                datos: {type: object}
      responses: {"201": {description: ok}}
  /pacientes/{id}:
    delete:
      parameters: [{name: id, in: path, required: true, schema: {type: string}}]
      responses: {"204": {description: ok}}
''');
      expect(document.title, 'Clínica');
      expect(document.operations.map((o) => '${o.method} ${o.path}'), [
        'GET /pacientes',
        'POST /pacientes',
        'DELETE /pacientes/{id}',
      ]);
      final get = document.operations.first;
      expect(get.title, 'Consultar paciente');
      expect(get.query.single.name, 'cedula');
      expect(get.query.single.required, isTrue);
      expect(get.blockers, isEmpty);
      expect(get.security, ['clave']);
      expect(
        get.responseFields.map((f) => f.path),
        containsAll(['body', 'body.nombres', 'body.eps']),
      );
      final post = document.operations[1];
      expect(post.title, 'crearPaciente');
      expect(post.bodyFields.map((f) => '${f.name}:${f.type}:${f.required}'), [
        'cedula:string:true',
        'edad:integer:false',
        'datos:object:false',
      ]);
      expect(document.operations.last.blockers, isNotEmpty);
      expect(document.security.map((s) => '${s.name}:${s.compatible}'), [
        'clave:true',
        'url:false',
        'oauth:false',
      ]);
      expect(
        document.resourcePathFor(get, 'https://api.example.com'),
        '/v1/pacientes',
      );
      expect(
        document.resourcePathFor(get, 'https://api.example.com/v1'),
        '/pacientes',
      );
    },
  );

  test('Swagger 2 JSON body parameters and invalid documents', () {
    final document = OpenApiDocument.parse(
      '{"swagger":"2.0","info":{"title":"Legacy"},"host":"api.example.com",'
      '"securityDefinitions":{"b":{"type":"basic"}},"paths":{"/citas":{"post":'
      '{"parameters":[{"in":"body","name":"body","schema":{"type":"object",'
      '"properties":{"fecha":{"type":"string","format":"date"}}}}],'
      '"responses":{"200":{"schema":{"type":"object","properties":'
      '{"id":{"type":"integer"}}}}}}}}}',
    );
    final post = document.operations.single;
    expect(post.bodyFields.single.name, 'fecha');
    expect(post.parameters, isEmpty);
    expect(post.responseFields.last.path, 'body.id');
    expect(document.security.single.itoneType, 'basic');
    expect(document.servers.single, 'https://api.example.com');
    expect(
      () => OpenApiDocument.parse('{"hola":1}'),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => OpenApiDocument.parse('a: [b'),
      throwsA(isA<FormatException>()),
    );
  });
}
