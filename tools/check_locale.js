// Проверка английских переводов: ищет русские строки в сценах и скриптах,
// которых нет в locale/en.po. Запуск: node tools/check_locale.js
const fs = require("fs");
const path = require("path");

const root = path.resolve(__dirname, "..");
const poPath = path.join(root, "locale", "en.po");

const unescape = (value) =>
  value.replace(/\\n/g, "\n").replace(/\\"/g, '"').replace(/\\\\/g, "\\");

function readMsgids() {
  const po = fs.readFileSync(poPath, "utf8");
  const ids = new Set();
  for (const line of po.split(/\r?\n/)) {
    const match = /^msgid "(.*)"$/.exec(line);
    if (!match) continue;
    const value = unescape(match[1]);
    if (value) ids.add(value);
  }
  return ids;
}

function walk(dir, extension, result = []) {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      walk(full, extension, result);
    } else if (entry.name.endsWith(extension)) {
      result.push(full);
    }
  }
  return result;
}

const hasCyrillic = (text) => /[А-Яа-яЁё]/.test(text);

function sceneStrings(file) {
  const text = fs.readFileSync(file, "utf8");
  const found = [];
  const prop = /^(text|placeholder_text|mode_title|mode_description|booster_name|booster_description) = "((?:[^"\\]|\\.)*)"$/gm;
  let match;
  while ((match = prop.exec(text)) !== null) {
    found.push(unescape(match[2]));
  }
  const array = /^booster_descriptions = Array\[String\]\(\[(.*)\]\)$/gm;
  while ((match = array.exec(text)) !== null) {
    const item = /"((?:[^"\\]|\\.)*)"/g;
    let value;
    while ((value = item.exec(match[1])) !== null) {
      found.push(unescape(value[1]));
    }
  }
  return found;
}

function scriptStrings(file) {
  const text = fs.readFileSync(file, "utf8");
  const found = [];
  const pattern = /tr\("((?:[^"\\]|\\.)*)"\)/g;
  let match;
  while ((match = pattern.exec(text)) !== null) {
    found.push(unescape(match[1]));
  }
  return found;
}

function resourceStrings(file) {
  const text = fs.readFileSync(file, "utf8");
  const found = [];
  const pattern = /^(display_name|description) = "((?:[^"\\]|\\.)*)"$/gm;
  let match;
  while ((match = pattern.exec(text)) !== null) {
    found.push(unescape(match[2]));
  }
  return found;
}

const msgids = readMsgids();
const missing = new Map();

function check(file, strings) {
  for (const value of strings) {
    if (!value || !hasCyrillic(value) || msgids.has(value)) continue;
    const relative = path.relative(root, file).replace(/\\/g, "/");
    if (!missing.has(relative)) missing.set(relative, []);
    if (!missing.get(relative).includes(value)) missing.get(relative).push(value);
  }
}

for (const file of walk(path.join(root, "scenes"), ".tscn")) check(file, sceneStrings(file));
for (const file of walk(path.join(root, "scripts"), ".gd")) check(file, scriptStrings(file));
for (const file of walk(path.join(root, "resources", "boosters"), ".tres")) check(file, resourceStrings(file));

if (missing.size === 0) {
  console.log("OK: все русские строки интерфейса есть в locale/en.po");
  process.exit(0);
}

console.error("Нет перевода в locale/en.po:");
for (const [file, values] of missing) {
  for (const value of values) {
    console.error(`  ${file}: ${JSON.stringify(value)}`);
  }
}
process.exit(1);
