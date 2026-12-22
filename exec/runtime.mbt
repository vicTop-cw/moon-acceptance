///|
/// moon-acceptance / exec · 与后端无关的文件读取实现。
///
/// 文件 IO 在 js 与 native 上走同一套 `moonbitlang/x/fs`，因此命令 / HTTP
/// 之外的两类执行器在双后端行为一致。

///|
/// 读取文本文件；不存在与读失败分开表达（前者不是错误，是观察结果）。
fn read_text_shared(path : String) -> FileText {
  if !@fs.path_exists(path) {
    return FileText::{
      exists: false,
      text: "",
      message: "文件不存在：" + path,
    }
  }
  FileText::{ exists: true, text: @fs.read_file_to_string(path), message: "", } catch {
    _ =>
      FileText::{ exists: true, text: "", message: "读取失败：" + path, }
  }
}

///|
/// 判断路径是否存在。
fn exists_shared(path : String) -> Bool {
  @fs.path_exists(path)
}

///|
/// 计算文件 sha256（小写 hex）；读失败返回空串。
fn sha256_shared(path : String) -> String {
  @crypto.bytes_to_hex_string(@crypto.sha256(@fs.read_file_to_bytes(path))) catch {
    _ => ""
  }
}

///|
/// 由 PATH 环境变量文本生成**候选可执行路径**（纯函数，不碰文件系统）。
///
/// 双后端共用同一套拼接规则，`command-exists` 判据因此不会因为换了后端
/// 就得出不同的候选集合。Windows 依次尝试空后缀与 `.exe` / `.cmd` / `.bat` / `.com`；
/// 其他平台只按原样名查找。空段（PATH 里连续分隔符）跳过——空目录会被
/// 解释成当前目录，属于 PATH 语义污染，不是「找到命令」。
fn which_candidates(
  path_env : String,
  name : String,
  sep : String,
  is_windows : Bool,
) -> Array[String] {
  let exts : Array[String] = if is_windows {
    ["", ".exe", ".cmd", ".bat", ".com"]
  } else {
    [""]
  }
  let joiner = if is_windows { "\\" } else { "/" }
  let out = []
  if name == "" {
    return out
  }
  for raw in path_env.split(sep) {
    let dir = strip_path_quotes(raw.trim().to_owned())
    if dir == "" {
      continue
    }
    let base = if dir.has_suffix("/") || dir.has_suffix("\\") {
      dir
    } else {
      dir + joiner
    }
    for ext in exts {
      out.push(base + name + ext)
    }
  }
  out
}

///|
/// 去掉 PATH 段两侧的**成对双引号**。
///
/// Windows 的 PATH 允许写带引号的目录（`"C:\Program Files\tool"`，路径含空格时
/// 这是官方支持的写法，系统自己也会写）。不去引号，拼出来的候选就是
/// `"C:\Program Files\tool"\moon.exe`——引号成了文件名的一部分，`is_file` 为假，
/// 于是装在带空格目录里的命令被 `command-exists` 判成「不存在」（假红）。
/// 只剥成对且紧贴两端的引号：`a"b` 这种畸形段原样保留，不猜用意。
fn strip_path_quotes(raw : String) -> String {
  let chars = []
  for ch in raw {
    chars.push(ch)
  }
  let n = chars.length()
  if n >= 2 && chars[0] == '"' && chars[n - 1] == '"' {
    let mut out = ""
    let mut i = 1
    while i < n - 1 {
      out = out + chars[i].to_string()
      i = i + 1
    }
    return out
  }
  raw
}

///|
/// 扫描 PATH 解析命令到可执行路径（双后端共用）。
///
/// 先认原样路径，再按 PATH 逐候选探测，找不到返回空串。
/// `sep` / `is_windows` 由各后端按自己的平台判定后传入——拼接规则同一套，
/// 因此 `command-exists` 判据在 js 与 native 上结论一致。
///
/// **候选必须是文件**：`path_exists` 对目录也为真，于是一个同名目录就能把
/// `command-exists: moon` 判成 pass，报告给出 `found=<目录>` 的假证据——
/// 判定内核「证据优先」在这里拿到的是错证据。`is_file` 谓词注入进来，
/// 纯逻辑因此能在测试里穷举（真实实现见 `is_file_path`）。
fn which_with(
  name : String,
  path_env : String,
  sep : String,
  is_windows : Bool,
  is_file : (String) -> Bool,
) -> String {
  if name == "" {
    return ""
  }
  if is_file(name) {
    return name
  }
  for cand in which_candidates(path_env, name, sep, is_windows) {
    if is_file(cand) {
      return cand
    }
  }
  ""
}

///|
/// 真实文件系统上的「是文件而不是目录」判定；读不到（权限/不存在/是目录）一律 false。
fn is_file_path(path : String) -> Bool {
  @fs.is_file(path) catch {
    _ => false
  }
}

///|
/// 用到真实文件系统的 `which_with`（双后端经此进入）。
fn which_with_path(
  name : String,
  path_env : String,
  sep : String,
  is_windows : Bool,
) -> String {
  which_with(name, path_env, sep, is_windows, is_file_path)
}

///|
/// 从进程环境取 PATH 并解析命令；PATH 缺失即「找不到」（不猜默认目录）。
fn which_from_env(name : String, sep : String, is_windows : Bool) -> String {
  let path_env = match @env.get_env_var("PATH") {
    Some(p) => p
    None => return ""
  }
  which_with_path(name, path_env, sep, is_windows)
}
