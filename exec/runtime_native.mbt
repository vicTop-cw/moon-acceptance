///|
/// moon-acceptance / exec · native 后端真实 IO。
///
/// 文件类判据走共享实现（`moonbitlang/x/fs` 在 native 上同样可用）；
/// 命令解析（`command-exists`）按 PATH 逐目录探测，与 js 后端同一套候选规则；
/// 命令执行与 HTTP 在本后端**显式 fail-closed**：返回「未启动 / 未到达」+ 明确理由，
/// 不静默假装成功——若上层把它当通过，判定内核仍会因缺证据判红。

///|
/// native 后端未接线的命令执行。
fn native_run_command(argv : Array[String], workdir : String) -> CommandOutcome {
  ignore(argv)
  ignore(workdir)
  CommandOutcome::{
    started: false,
    exit_code: -1,
    stdout: "",
    stderr: "",
    message: "native 后端未接线命令执行：请用 js 后端跑 command 判据",
  }
}

///|
/// native 后端未接线的 HTTP。
fn native_http_get(url : String) -> HttpOutcome {
  ignore(url)
  HttpOutcome::{
    reached: false,
    status: 0,
    body: "",
    message: "native 后端未接线 HTTP：请用 js 后端跑 http 判据",
  }
}

///|
/// native 后端的命令解析：按 PATH 逐目录探测，找不到返回空串。
///
/// 与 js 后端共用 `which_with_path`——先认原样路径，再按 PATH 拼接候选。
/// Windows 上额外尝试 `.exe` / `.cmd` / `.bat` / `.com`，因此
/// `command-exists: moon` 在双后端结论一致。
/// **本后端仍不做命令执行**（`command` 判据失败，见 `native_run_command`）。
fn native_which(name : String) -> String {
  let is_windows = match @env.get_env_var("OS") {
    Some(v) => v == "Windows_NT"
    None => false
  }
  let sep = if is_windows { ";" } else { ":" }
  which_from_env(name, sep, is_windows)
}

///|
/// 取 native 后端的副作用端口。
pub fn real_io() -> Io {
  Io::{
    cmd_fn: native_run_command,
    http_fn: native_http_get,
    read_fn: read_text_shared,
    exists_fn: exists_shared,
    sha_fn: sha256_shared,
    which_fn: native_which,
  }
}
