///|
/// moon-acceptance / exec · js 后端真实 IO。
///
/// 命令执行经 `node:child_process` 的 `spawnSync`（argv 形态，不经 shell）；
/// HTTP 经系统 `curl`（同步、零依赖）；文件读写复用共享实现。

///|
/// node `spawnSync` 的 options 对象（由 FFI 构造，MoonBit 侧不直接构造 JS 对象）。
#external
priv type JsSpawnOptions

///|
/// node `spawnSync` 的返回值对象。
#external
priv type JsSpawnResult

///|
/// 构造 options：cwd 为空时用当前工作目录。
extern "js" fn make_spawn_options(cwd : String) -> JsSpawnOptions =
  #| (cwd) => ({ cwd: cwd && cwd.length > 0 ? cwd : undefined, encoding: "utf8" })

///|
/// 同步拉起一个进程。
#module("node:child_process")
extern "js" fn spawn_sync(
  program : String,
  args : FixedArray[String],
  options : JsSpawnOptions,
) -> JsSpawnResult = "spawnSync"

///|
extern "js" fn JsSpawnResult::status(self : JsSpawnResult) -> Int32 =
  #| (r) => (r.status === null || r.status === undefined) ? -1 : r.status

///|
extern "js" fn JsSpawnResult::stdout_text(self : JsSpawnResult) -> String =
  #| (r) => (r.stdout === null || r.stdout === undefined) ? "" : String(r.stdout)

///|
extern "js" fn JsSpawnResult::stderr_text(self : JsSpawnResult) -> String =
  #| (r) => (r.stderr === null || r.stderr === undefined) ? "" : String(r.stderr)

///|
extern "js" fn JsSpawnResult::has_error(self : JsSpawnResult) -> Bool =
  #| (r) => !!(r.error)

///|
extern "js" fn JsSpawnResult::error_text(self : JsSpawnResult) -> String =
  #| (r) => (r.error === null || r.error === undefined) ? "" : String(r.error)

///|
/// 用 `curl` 发一次同步 GET，返回 `(body, status)`；命令失败时 status 为 0。
fn curl_get(url : String) -> (String, Int32, String) {
  let argv = [
    "curl", "-s", "-o", "-", "-w", "\n%{http_code}", "--max-time", "30", url,
  ]
  let r = spawn_sync("curl", args_tail(argv), make_spawn_options(""))
  if r.has_error() {
    return ("", 0, r.error_text())
  }
  if r.status() != 0 {
    return (
      "",
      0,
      "curl 退出码 " + r.status().to_string() + "：" + r.stderr_text(),
    )
  }
  let out = r.stdout_text()
  // 末行是 `curl -w` 写入的状态码，其余是响应体。
  let mut body = ""
  let mut code = 0
  let parts = out.split("\n")
  let lines = []
  for p in parts {
    lines.push(p.to_owned())
  }
  if lines.length() >= 2 {
    let code_text = lines[lines.length() - 1].trim().to_owned()
    try {
      code = @string.parse_int(code_text)
    } catch {
      _ => code = 0
    }
    let mut i = 0
    while i < lines.length() - 1 {
      if i > 0 {
        body = body + "\n"
      }
      body = body + lines[i]
      i = i + 1
    }
  } else if lines.length() == 1 {
    body = lines[0]
  }
  (body, code, "")
}

///|
/// 平台名（`win32` / `linux` / `darwin` …），用于选择命令查找工具。
extern "js" fn js_platform() -> String =
  #| () => process.platform

///|
/// 取 js 后端的真实副作用端口。
pub fn real_io() -> Io {
  Io::{
    cmd_fn: js_run_command,
    http_fn: js_http_get,
    read_fn: read_text_shared,
    exists_fn: exists_shared,
    sha_fn: sha256_shared,
    which_fn: js_which,
  }
}

///|
/// 命令解析适配器：先按原样路径判断，再按 PATH 逐目录探测。
///
/// 不再 spawn `where` / `which`——那会多起一个进程、依赖该工具存在，
/// 且与 native 后端走两套规则。现在双后端共用 `which_with_path`，
/// 候选集合（Windows 含 `.exe`/`.cmd`/`.bat`/`.com`）逐字节一致。
fn js_which(name : String) -> String {
  let is_windows = js_platform() == "win32"
  let sep = if is_windows { ";" } else { ":" }
  which_from_env(name, sep, is_windows)
}

///|
/// 进程执行适配器。
fn js_run_command(argv : Array[String], workdir : String) -> CommandOutcome {
  if argv.length() == 0 {
    return CommandOutcome::{
      started: false,
      exit_code: -1,
      stdout: "",
      stderr: "",
      message: "空命令",
    }
  }
  let r = spawn_sync(argv[0], args_tail(argv), make_spawn_options(workdir))
  if r.has_error() {
    return CommandOutcome::{
      started: false,
      exit_code: -1,
      stdout: "",
      stderr: r.stderr_text(),
      message: r.error_text(),
    }
  }
  CommandOutcome::{
    started: true,
    exit_code: r.status(),
    stdout: r.stdout_text(),
    stderr: r.stderr_text(),
    message: "",
  }
}

///|
/// HTTP 适配器。
fn js_http_get(url : String) -> HttpOutcome {
  let (body, status, err) = curl_get(url)
  if status == 0 {
    HttpOutcome::{ reached: false, status: 0, body: "", message: err, }
  } else {
    HttpOutcome::{ reached: true, status, body, message: "", }
  }
}

///|
/// 取 argv 的尾部（去掉程序名），构造 node 侧需要的参数数组。
fn args_tail(argv : Array[String]) -> FixedArray[String] {
  let out = []
  let mut i = 1
  while i < argv.length() {
    out.push(argv[i])
    i = i + 1
  }
  FixedArray::from_iter(out.iter())
}
