import assert from "node:assert/strict";
import { readdirSync, readFileSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";

const directory = path.resolve("sfdx-source/checkr");
const auraEnabled = String.raw`@AuraEnabled\b(?:\s*\([^)]*\))?`;

function parseClasses(source) {
  // Mask literals as well as comments so their braces and keywords are ignored.
  const code = source.replace(
    /'(?:\\.|[^'\\])*'|\/\/[^\n]*|\/\*[\s\S]*?\*\//g,
    (match) => match.replace(/[^\r\n]/g, " ")
  );
  const firstClass = /\bclass\s+\w+/i.exec(code);
  if (!firstClass || /@IsTest\b/i.test(code.slice(0, firstClass.index))) {
    return { code: "", classes: [] };
  }

  const classes = [];
  const openClasses = [];
  let depth = 0;
  for (const token of code.matchAll(/\bclass\s+(\w+)[^{};]*\{|[{}]/gi)) {
    if (token[0] === "}") {
      if (openClasses.at(-1)?.depth === depth) {
        const declaration = openClasses.pop();
        declaration.body = code.slice(declaration.start, token.index);
      }
      depth--;
      continue;
    }

    depth++;
    if (token[1]) {
      const name = token[1];
      const parent = openClasses.at(-1);
      const declaration = {
        name,
        qualifiedName: parent ? `${parent.qualifiedName}.${name}` : name,
        start: token.index + token[0].length,
        depth
      };
      classes.push(declaration);
      openClasses.push(declaration);
    }
  }
  return { code, classes };
}

function parameterTypeNames(parameters) {
  // A comma inside a generic type does not start a new parameter. The last
  // identifier in each parameter is its name. The others are its types.
  const names = [];
  let typeNames = [];
  let depth = 0;
  for (const [token] of parameters.matchAll(/\w+(?:\.\w+)*|[<>,]/g)) {
    if (token === "<") {
      depth++;
    } else if (token === ">") {
      depth--;
    } else if (token !== ",") {
      typeNames.push(token);
    } else if (depth === 0) {
      names.push(...typeNames.slice(0, -1));
      typeNames = [];
    }
  }
  return names.concat(typeNames.slice(0, -1));
}

function findRequestClasses(sources) {
  const files = sources.map(parseClasses);
  const packageClasses = new Map(
    files.flatMap(({ classes }) =>
      classes.map((declaration) => [
        declaration.qualifiedName.toLowerCase(),
        declaration
      ])
    )
  );
  const method = new RegExp(
    String.raw`${auraEnabled}\s+(?:public|global)\s+static\s+[\w<>,.\s]+?\s+\w+\s*\(([^)]*)\)`,
    "gi"
  );
  const requests = new Set();
  for (const { code, classes } of files) {
    for (const [, parameters] of code.matchAll(method)) {
      for (const name of parameterTypeNames(parameters)) {
        const key = name.toLowerCase();
        const declaration =
          classes.find(({ name }) => name.toLowerCase() === key) ??
          packageClasses.get(key);
        if (declaration) {
          requests.add(declaration);
        }
      }
    }
  }
  return [...requests];
}

function invalidMembers({ qualifiedName, body }) {
  const tokens = new RegExp(`${auraEnabled}|[{}]`, "gi");
  const failures = [];
  let depth = 0;
  for (const { 0: token, index } of body.matchAll(tokens)) {
    if (token === "{") {
      depth++;
    } else if (token === "}") {
      depth--;
    } else if (depth === 0) {
      const rest = body.slice(index + token.length);
      const member = /^\s*([\w<>,.\s[\]]+?)\s+(\w+)\s*([({;=])/i.exec(rest);
      assert.ok(
        member,
        `Could not read @AuraEnabled member of ${qualifiedName}`
      );
      const [declaration, modifiersAndType, name, delimiter] = member;
      if (delimiter === "(") {
        continue;
      }
      if (
        delimiter !== "{" ||
        !/^public\s/i.test(modifiersAndType) ||
        !/^\s*get\s*;\s*set\s*;\s*}/i.test(rest.slice(declaration.length))
      ) {
        failures.push(
          `${qualifiedName}.${name} must be a public { get; set; } property. Aura leaves fields null when deserializing LWC arguments.`
        );
      }
    }
  }
  return failures;
}

const requests = findRequestClasses(
  readdirSync(directory, { recursive: true })
    .filter((file) => file.endsWith(".cls"))
    .map((file) => readFileSync(path.join(directory, file), "utf8"))
);

test("Aura request DTOs found", () => {
  assert.deepEqual(requests.map(({ qualifiedName }) => qualifiedName).sort(), [
    "CKR_AdHocItemRequest",
    "CKR_ChecklistInstanceCreateRequest",
    "CKR_ChecklistItemUpdateRequest"
  ]);
});

test("Aura request DTO members are properties", () => {
  const failures = requests.flatMap(invalidMembers).sort();
  assert.ok(failures.length === 0, failures.join("\n"));
});

test("parser checks request fields and properties, including nested generic types", () => {
  const fixtures = [
    `public class Controller {
      @AuraEnabled(cacheable=true)
      public static Response save(
        Map<Id, List<Controller.FieldRequest>> records, PropertyRequest request
      ) { return null; }
      public class FieldRequest {
        @AuraEnabled public Id recordId;
        @AuraEnabled public String label() { return 'text with } //'; }
      }
      public class PropertyRequest {
        // @AuraEnabled public Id ignored;
        @AuraEnabled public Id recordId { get; set; }
      }
    }`,
    `public class Response {
      @AuraEnabled public Id recordId;
    }`,
    `@IsTest
    private class ControllerTest {
      @AuraEnabled public static void save(Response request) {}
    }`
  ];
  const detected = findRequestClasses(fixtures);
  assert.deepEqual(
    detected.map(({ qualifiedName }) => qualifiedName),
    ["Controller.FieldRequest", "Controller.PropertyRequest"]
  );
  assert.deepEqual(detected.flatMap(invalidMembers), [
    "Controller.FieldRequest.recordId must be a public { get; set; } property. Aura leaves fields null when deserializing LWC arguments."
  ]);
});
