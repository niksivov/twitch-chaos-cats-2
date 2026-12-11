// Локальный сервер Web-клиента: отдаёт build/web и проксирует /ws
// на игровой сервер Godot (по умолчанию 127.0.0.1:8080).
//
// Запуск: node tools/serve_web.js
// Переменные: PORT (8090), WS_PORT (8080), WS_HOST (127.0.0.1),
// WEB_ROOT (build/web).
//
// Если рядом с файлом лежит .br или .gz (tools/compress_web.js), отдаёт его
// с Content-Encoding по заголовку Accept-Encoding. pck не сжимается.
// Файлы с хэшем в имени (tools/hash_web.js) кэшируются навсегда (immutable),
// остальные (index.html) ревалидируются по ETag содержимого.

const crypto = require("crypto");
const http = require("http");
const fs = require("fs");
const net = require("net");
const path = require("path");

const ROOT = path.resolve(
	process.env.WEB_ROOT || path.join(__dirname, "..", "build", "web")
);
const PORT = Number(process.env.PORT || 8090);
const WS_PORT = Number(process.env.WS_PORT || 8080);
const WS_HOST = process.env.WS_HOST || "127.0.0.1";

const MIME = {
	".html": "text/html; charset=utf-8",
	".js": "text/javascript; charset=utf-8",
	".wasm": "application/wasm",
	".pck": "application/octet-stream",
	".png": "image/png",
	".svg": "image/svg+xml",
	".ico": "image/x-icon",
	".json": "application/json; charset=utf-8",
	".css": "text/css; charset=utf-8",
	".webmanifest": "application/manifest+json",
	".txt": "text/plain; charset=utf-8",
};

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

const ENCODINGS = [
	{ name: "br", ext: ".br" },
	{ name: "gzip", ext: ".gz" },
];

// Хэшированное имя от tools/hash_web.js: index.<10 hex>.<ext>.
const HASHED_NAME = /\.([0-9a-f]{10})\./;
const etagCache = new Map();

function isHashed(filePath) {
	return HASHED_NAME.test(path.basename(filePath));
}

function nameHash(filePath) {
	const match = path.basename(filePath).match(HASHED_NAME);
	return match ? match[1] : null;
}

// ETag по содержимому: переживает деплой, который не изменил файл.
function contentEtag(filePath, stat, callback) {
	const key = `${filePath}|${stat.size}|${stat.mtimeMs}`;
	const cached = etagCache.get(key);
	if (cached) {
		callback(cached);
		return;
	}
	const hash = crypto.createHash("sha1");
	const stream = fs.createReadStream(filePath);
	stream.on("data", (chunk) => hash.update(chunk));
	stream.on("error", () => callback(null));
	stream.on("end", () => {
		const tag = hash.digest("hex");
		etagCache.set(key, tag);
		callback(tag);
	});
}

// Разбор Accept-Encoding с q-значениями: br;q=1, gzip;q=0.5, *;q=0.
function acceptsEncoding(req, name) {
	const header = req.headers["accept-encoding"];
	if (!header) {
		return false;
	}
	let explicit = null;
	let wildcard = false;
	for (const part of header.split(",")) {
		const [rawName, ...params] = part.trim().toLowerCase().split(";");
		const token = rawName.trim();
		if (!token) {
			continue;
		}
		let q = 1;
		for (const param of params) {
			const match = param.trim().match(/^q=([0-9.]+)$/);
			if (match) {
				q = Number(match[1]);
			}
		}
		if (token === name || (name === "gzip" && token === "x-gzip")) {
			explicit = q > 0;
		} else if (token === "*") {
			wildcard = q > 0;
		}
	}
	return explicit === null ? wildcard : explicit;
}

// Готовый сжатый вариант, если он есть и не старше оригинала.
function pickEncoding(req, filePath, stat) {
	if (!COMPRESSIBLE.has(path.extname(filePath).toLowerCase())) {
		return null;
	}
	for (const encoding of ENCODINGS) {
		if (!acceptsEncoding(req, encoding.name)) {
			continue;
		}
		const variantPath = filePath + encoding.ext;
		try {
			const variantStat = fs.statSync(variantPath);
			if (variantStat.isFile() && variantStat.mtimeMs >= stat.mtimeMs) {
				return { name: encoding.name, path: variantPath, stat: variantStat };
			}
		} catch {
			// Варианта нет — попробуем следующее кодирование.
		}
	}
	return null;
}

function fileHeaders(stat, filePath, encoding, etag) {
	const ext = path.extname(filePath).toLowerCase();
	const headers = {
		"Content-Type": MIME[ext] || "application/octet-stream",
		"Cache-Control": isHashed(filePath)
			? "public, max-age=31536000, immutable"
			: "no-cache",
		"ETag": `"${etag}${encoding ? "-" + encoding : ""}"`,
		"Last-Modified": stat.mtime.toUTCString(),
		"X-Content-Type-Options": "nosniff",
	};
	if (COMPRESSIBLE.has(ext)) {
		headers["Vary"] = "Accept-Encoding";
	}
	if (encoding) {
		headers["Content-Encoding"] = encoding;
	}
	return headers;
}

function isFresh(req, headers) {
	const ifNoneMatch = req.headers["if-none-match"];
	if (ifNoneMatch && ifNoneMatch.split(",").some((tag) => tag.trim() === headers.ETag)) {
		return true;
	}
	const ifModifiedSince = req.headers["if-modified-since"];
	if (ifModifiedSince) {
		const since = Date.parse(ifModifiedSince);
		const modified = Date.parse(headers["Last-Modified"]);
		if (!Number.isNaN(since) && !Number.isNaN(modified) && modified <= since) {
			return true;
		}
	}
	return false;
}

function sendFile(req, res, filePath) {
	fs.stat(filePath, (err, stat) => {
		if (err || !stat.isFile()) {
			res.writeHead(404, { "Content-Type": "text/plain; charset=utf-8" });
			res.end("Not found");
			return;
		}
		const variant = pickEncoding(req, filePath, stat);
		const target = variant ? variant.stat : stat;
		const targetPath = variant ? variant.path : filePath;
		const encoding = variant ? variant.name : null;

		const send = (etag) => {
			const headers = fileHeaders(target, filePath, encoding, etag);
			if (isFresh(req, headers)) {
				res.writeHead(304, headers);
				res.end();
				return;
			}
			headers["Content-Length"] = target.size;
			res.writeHead(200, headers);
			if (req.method === "HEAD") {
				res.end();
				return;
			}
			const stream = fs.createReadStream(targetPath);
			stream.on("error", () => res.destroy());
			stream.pipe(res);
		};

		const hashInName = isHashed(filePath) ? nameHash(filePath) : null;
		if (hashInName) {
			send(hashInName);
			return;
		}
		contentEtag(targetPath, target, (etag) => {
			send(etag || `${target.size.toString(16)}-${Math.floor(target.mtimeMs).toString(16)}`);
		});
	});
}

function sendHealth(req, res) {
	res.writeHead(200, {
		"Content-Type": "application/json; charset=utf-8",
		"Cache-Control": "no-store",
	});
	if (req.method === "HEAD") {
		res.end();
		return;
	}
	res.end(JSON.stringify({ ok: true, ws: `${WS_HOST}:${WS_PORT}` }));
}

const server = http.createServer((req, res) => {
	let pathname;
	try {
		pathname = decodeURIComponent(new URL(req.url, "http://localhost").pathname);
	} catch {
		res.writeHead(400, { "Content-Type": "text/plain; charset=utf-8" });
		res.end("Bad request");
		return;
	}
	if (pathname === "/healthz") {
		sendHealth(req, res);
		return;
	}
	if (pathname === "/") {
		pathname = "/index.html";
	}
	const filePath = path.resolve(ROOT, "." + pathname);
	if (filePath !== ROOT && !filePath.startsWith(ROOT + path.sep)) {
		res.writeHead(403, { "Content-Type": "text/plain; charset=utf-8" });
		res.end("Forbidden");
		return;
	}
	sendFile(req, res, filePath);
});

// Прокси WebSocket: сохраняем исходный HTTP-запрос (включая /ws) и
// перекладываем байты между браузером и сервером Godot.
server.on("upgrade", (req, socket, head) => {
	const upstream = net.connect(WS_PORT, WS_HOST);
	const close = () => {
		socket.destroy();
		upstream.destroy();
	};
	upstream.setTimeout(10000, close);
	upstream.on("error", close);
	socket.on("error", close);
	upstream.on("connect", () => {
		upstream.setTimeout(0);
		upstream.setNoDelay(true);
		socket.setNoDelay(true);
		const lines = [`${req.method} ${req.url} HTTP/${req.httpVersion}`];
		for (let i = 0; i < req.rawHeaders.length; i += 2) {
			lines.push(`${req.rawHeaders[i]}: ${req.rawHeaders[i + 1]}`);
		}
		upstream.write(lines.join("\r\n") + "\r\n\r\n");
		if (head && head.length > 0) {
			upstream.write(head);
		}
		socket.pipe(upstream);
		upstream.pipe(socket);
	});
});

server.listen(PORT, "0.0.0.0", () => {
	console.log(`WEB: http://0.0.0.0:${PORT} (статика ${ROOT})`);
	console.log(`WS: /ws -> ws://${WS_HOST}:${WS_PORT}`);
});
