// Присваивает статике Web-клиента имена с хэшем содержимого и патчит index.html.
// Имя с хэшем позволяет отдавать файл с Cache-Control: immutable — тогда
// повторные визиты и деплой без изменений не перекачивают его вовсе.
//
// Запуск: node tools/hash_web.js [каталог]
// По умолчанию — build/web. Выполняется после экспорта и до compress_web.js.
//
// Группа executable (wasm + audio worklets) получает общий хэш: движок
// выводит имена worklet-файлов из executable и они должны совпадать.
// index.html не переименовывается: он всегда отдаётся с no-cache.

const fs = require("fs");
const path = require("path");
const crypto = require("crypto");

const ROOT = path.resolve(process.argv[2] || path.join(__dirname, "..", "build", "web"));
const HASH_LEN = 10;

function file(name) {
	return path.join(ROOT, name);
}

function exists(name) {
	return fs.existsSync(file(name));
}

function size(name) {
	return fs.statSync(file(name)).size;
}

function hashFiles(names) {
	const hash = crypto.createHash("sha256");
	for (const name of [...names].sort()) {
		hash.update(name);
		hash.update(fs.readFileSync(file(name)));
	}
	return hash.digest("hex").slice(0, HASH_LEN);
}

// index.wasm -> index.<hash>.wasm; index.audio.worklet.js -> index.<hash>.audio.worklet.js
function hashed(name, hash) {
	const dot = name.indexOf(".");
	return name.slice(0, dot) + "." + hash + name.slice(dot);
}

function rename(oldName, newName) {
	if (oldName === newName) {
		return;
	}
	for (const suffix of ["", ".br", ".gz"]) {
		if (!exists(oldName + suffix)) {
			continue;
		}
		fs.rmSync(file(newName + suffix), { force: true });
		fs.renameSync(file(oldName + suffix), file(newName + suffix));
	}
}

if (!exists("index.html")) {
	console.error("Нет index.html в " + ROOT);
	process.exit(1);
}

let html = fs.readFileSync(file("index.html"), "utf8");
const configMatch = html.match(/const GODOT_CONFIG = (\{.*?\});\r?\n/);
if (!configMatch) {
	console.error("Не найден GODOT_CONFIG в index.html");
	process.exit(1);
}
const config = JSON.parse(configMatch[1]);
const exe = String(config.executable || "index");

// Уже обработанная сборка: исходных имён нет, повторно ничего не делаем.
if (!exists(exe + ".wasm")) {
	if (exists(exe + ".pck") === false && config.mainPack) {
		console.log("Сборка уже с хэшами — пропуск");
		process.exit(0);
	}
	console.error("Нет " + exe + ".wasm в " + ROOT);
	process.exit(1);
}

const pckOld = config.mainPack || `${exe}.pck`;
const wasmOld = `${exe}.wasm`;
const jsOld = `${exe}.js`;
const workletOld = [`${exe}.audio.worklet.js`, `${exe}.audio.position.worklet.js`].filter(exists);

if (!exists(pckOld) || !exists(jsOld)) {
	console.error("Не хватает " + pckOld + " или " + jsOld);
	process.exit(1);
}

// Группа движка: wasm и worklets меняются вместе, имя у них общее.
const exeHash = hashFiles([wasmOld, ...workletOld]);
const newExe = `${exe}.${exeHash}`;
const pckHash = hashFiles([pckOld]);
const pckNew = hashed(pckOld, pckHash);
const jsHash = hashFiles([jsOld]);
const jsNew = hashed(jsOld, jsHash);

rename(wasmOld, `${newExe}.wasm`);
for (const name of workletOld) {
	rename(name, name.replace(`${exe}.`, `${newExe}.`));
}
rename(pckOld, pckNew);
rename(jsOld, jsNew);

// Сплэш и иконки: имена берём из самой оболочки.
const splashMatch = html.match(/<img id="status-splash"[^>]*\ssrc="([^"]+)"/);
const splashOld = splashMatch ? splashMatch[1] : null;
const iconMatches = [...html.matchAll(/(<link[^>]*\shref=")([^"]+)(")/g)];
const iconOld = iconMatches
	.map((m) => m[2])
	.filter((name) => !name.startsWith("http") && exists(name));

const renamed = new Set([
	`${newExe}.wasm`,
	...workletOld.map((name) => name.replace(`${exe}.`, `${newExe}.`)),
	pckNew,
	jsNew,
]);

if (splashOld && exists(splashOld)) {
	const splashNew = hashed(splashOld, hashFiles([splashOld]));
	rename(splashOld, splashNew);
	renamed.add(splashNew);
	html = html.split(`src="${splashOld}"`).join(`src="${splashNew}"`);
}

for (const name of iconOld) {
	const newName = hashed(name, hashFiles([name]));
	rename(name, newName);
	renamed.add(newName);
	html = html.split(`href="${name}"`).join(`href="${newName}"`);
}

// Обновляем конфиг движка: executable, mainPack и размеры.
config.executable = newExe;
config.mainPack = pckNew;
config.fileSizes = {
	[pckNew]: size(pckNew),
	[`${newExe}.wasm`]: size(`${newExe}.wasm`),
};
html = html.replace(configMatch[0], "const GODOT_CONFIG = " + JSON.stringify(config) + ";\n");
html = html.split(`src="${jsOld}"`).join(`src="${jsNew}"`);
fs.writeFileSync(file("index.html"), html);

// Убираем хэшированные файлы прошлых сборок (и их сжатые варианты).
for (const entry of fs.readdirSync(ROOT)) {
	if (!/\.([0-9a-f]{10})\./.test(entry) && !/\.([0-9a-f]{10})\.(br|gz)$/.test(entry)) {
		continue;
	}
	if (renamed.has(entry) || entry === "index.html" || entry === "index.html.br" || entry === "index.html.gz") {
		continue;
	}
	if (entry.startsWith(exe + ".")) {
		fs.rmSync(file(entry), { force: true });
	}
}

console.log("executable: " + exe + " -> " + newExe);
console.log("pck: " + pckOld + " -> " + pckNew);
console.log("js: " + jsOld + " -> " + jsNew);
if (splashOld) {
	console.log("splash: " + splashOld + " -> " + html.match(/<img id="status-splash"[^>]*\ssrc="([^"]+)"/)[1]);
}
