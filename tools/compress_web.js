// Предсжатие статики Web-клиента: рядом с файлом кладутся .br (brotli q10)
// и .gz (gzip -9), их отдаёт tools/serve_web.js по Accept-Encoding.
//
// Запуск: node tools/compress_web.js [каталог]
// По умолчанию — build/web. Выполняется после hash_web.js и до раздачи.
// pck не сжимается: внутри уже сжатые текстуры, выигрыш около 5%.

const fs = require("fs");
const path = require("path");
const zlib = require("zlib");

const ROOT = path.resolve(process.argv[2] || path.join(__dirname, "..", "build", "web"));
const MIN_SIZE = 1024;
const BROTLI_QUALITY = 10;
const GZIP_LEVEL = 9;

const COMPRESSIBLE = new Set([
	".html",
	".js",
	".wasm",
	".json",
	".css",
	".svg",
	".txt",
	".webmanifest",
]);

const VARIANTS = [
	{
		ext: ".br",
		encode: (buf) =>
			zlib.brotliCompressSync(buf, {
				params: {
					[zlib.constants.BROTLI_PARAM_QUALITY]: BROTLI_QUALITY,
					[zlib.constants.BROTLI_PARAM_SIZE_HINT]: buf.length,
				},
			}),
	},
	{
		ext: ".gz",
		encode: (buf) => zlib.gzipSync(buf, { level: GZIP_LEVEL }),
	},
];

function walk(dir) {
	const out = [];
	for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
		const p = path.join(dir, entry.name);
		if (entry.isDirectory()) {
			out.push(...walk(p));
		} else {
			out.push(p);
		}
	}
	return out;
}

function isFresh(source, variant) {
	try {
		return fs.statSync(variant).mtimeMs >= fs.statSync(source).mtimeMs;
	} catch {
		return false;
	}
}

function mib(bytes) {
	return (bytes / 1048576).toFixed(2) + " MiB";
}

if (!fs.existsSync(ROOT)) {
	console.error("Нет каталога сборки: " + ROOT);
	process.exit(1);
}

const files = walk(ROOT)
	.filter((p) => COMPRESSIBLE.has(path.extname(p).toLowerCase()))
	.filter((p) => fs.statSync(p).size >= MIN_SIZE)
	.sort((a, b) => fs.statSync(b).size - fs.statSync(a).size);

if (files.length === 0) {
	console.log("Нет файлов для сжатия в " + ROOT);
	process.exit(0);
}

const totals = {};
let skipped = 0;

for (const file of files) {
	const source = fs.readFileSync(file);
	const before = fs.readFileSync(file).length;

	for (const variant of VARIANTS) {
		const target = file + variant.ext;
		if (isFresh(file, target)) {
			skipped++;
			continue;
		}
		const encoded = variant.encode(source);
		fs.writeFileSync(target, encoded);
		const key = variant.ext;
		totals[key] = (totals[key] || 0) + encoded.length;
		console.log(
			"  " + path.relative(ROOT, file) + variant.ext + ": " +
			mib(before) + " -> " + mib(encoded.length)
		);
	}
}

for (const variant of VARIANTS) {
	const sum = totals[variant.ext];
	if (sum !== undefined) {
		console.log(variant.ext + " итого: " + mib(sum));
	}
}
console.log("Файлов: " + files.length + ", пропущено свежих вариантов: " + skipped);
