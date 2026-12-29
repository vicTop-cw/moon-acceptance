///|
/// 白盒测试：PATH 候选路径构造（纯函数，双后端同源）。
///
/// 这层不碰文件系统，因此能在 js 与 native 上跑出完全相同的断言；
/// 真正的存在性探测在 `native_which` / `js_which` 里做。

///|
/// POSIX 形态：冒号分隔，只有原样名一个候选。
test "which_candidates_posix" {
  let got = which_candidates("/usr/bin:/bin", "moon", ":", false)
  assert_eq(got.length(), 2)
  assert_eq(got[0], "/usr/bin/moon")
  assert_eq(got[1], "/bin/moon")
}

///|
/// Windows 形态：分号分隔，逐扩展名展开（原样名排在最前）。
test "which_candidates_windows_expands_extensions" {
  let got = which_candidates("C:\\tools;D:\\bin", "moon", ";", true)
  assert_eq(got.length(), 10)
  assert_eq(got[0], "C:\\tools\\moon")
  assert_eq(got[1], "C:\\tools\\moon.exe")
  assert_eq(got[4], "C:\\tools\\moon.com")
  assert_eq(got[5], "D:\\bin\\moon")
  assert_eq(got[9], "D:\\bin\\moon.com")
}

///|
/// 目录末尾已带分隔符时不重复拼接（`C:\tools\` 而不是 `C:\tools\\`）。
test "which_candidates_keeps_trailing_separator" {
  let got = which_candidates("C:\\tools\\", "git", ";", true)
  assert_eq(got[0], "C:\\tools\\git")
  let posix = which_candidates("/usr/bin/", "git", ":", false)
  assert_eq(posix[0], "/usr/bin/git")
}

///|
/// **负路径**：空段跳过（PATH 里的 `::` 会被解释成当前目录，属于污染）、
/// 空命令名不产生任何候选——不允许「凑巧命中当前目录里的同名文件」。
test "which_candidates_skips_empty_segments" {
  let got = which_candidates("/usr/bin::/bin:", "moon", ":", false)
  assert_eq(got.length(), 2)
  assert_eq(got[0], "/usr/bin/moon")
  assert_eq(got[1], "/bin/moon")
  assert_eq(which_candidates("/usr/bin", "", ":", false).length(), 0)
  assert_eq(which_candidates("", "moon", ":", false).length(), 0)
}

///|
/// 白盒测试：PATH 段两侧的成对双引号要先剥掉（回归锁：BUG-44）。
///
/// Windows 的 PATH 允许 `"C:\Program Files\tool"`（含空格目录的官方写法）。
/// 不剥引号，候选就是 `"C:\Program Files\tool"\moon.exe` —— 引号成了文件名的一部分，
/// `is_file` 为假，装在带空格目录里的命令被 `command-exists` 判成「不存在」。
test "which_candidates_strips_surrounding_quotes" {
  let got = which_candidates(
    "\"C:\\Program Files\\tool\";C:\\bin", "moon", ";", true,
  )
  assert_eq(got[0], "C:\\Program Files\\tool\\moon")
  assert_eq(got[1], "C:\\Program Files\\tool\\moon.exe")
  assert_true(got.contains("C:\\bin\\moon.exe"))
  // 只有成对且紧贴两端的引号才剥：畸形段原样保留，不猜用意。
  let odd = which_candidates("a\"b", "moon", ";", true)
  assert_eq(odd[0], "a\"b\\moon")
  assert_eq(strip_path_quotes("\"\""), "")
  assert_eq(strip_path_quotes("\"C:\\x\""), "C:\\x")
}

///|
/// 白盒测试：指标取值只认「第一个能解析的数值」。
///
/// 旧实现把整段 `1.2.3` 当字面量、解析失败后报「未找到数值」——
/// 文件里明明有数却判红；`1e5` 则被截成 `1`，静默读错。
test "first_number_stops_at_second_dot" {
  assert_eq(first_number("version 1.2.3"), Some(1.2))
  assert_eq(first_number("覆盖率 85.5%"), Some(85.5))
  assert_eq(first_number("-5"), Some(-5.0))
  assert_eq(first_number("1e5"), Some(100000.0))
}

///|
/// 回归锁：文首孤立的 `-` / `+` / `.`（非数值片段）不得吞掉后面的真数值。
test "first_number_skips_lone_symbols_before_number" {
  assert_eq(first_number("build - ok\nscore: 42"), Some(42.0))
  assert_eq(first_number("a + b = 7"), Some(7.0))
  assert_eq(first_number("x.y 9"), Some(9.0))
  assert_eq(first_number("- 3.5"), Some(3.5))
}

///|
/// **负路径**：没有数值字面量时返回 None（不臆造 0）。
test "first_number_returns_none_without_number" {
  assert_eq(first_number("no digits here"), None)
  assert_eq(first_number("+-."), None)
  assert_eq(first_number(""), None)
}

///|
/// 白盒测试：`command-exists` 的候选必须**是文件**，目录不算命中。
///
/// 回归锁：旧实现用 `path_exists`，而它对目录同样为真——仓根一个叫 `docs` 的
/// 目录就能把 `command-exists: docs` 判成 pass，证据写成 `found=docs`。
/// 「命令存在」被一份目录名满足，这是判定内核拿到的错证据。
/// 谓词注入后本层纯逻辑可穷举，不必依赖真实文件系统。
test "which_rejects_directory_candidate" {
  // 全部候选都「存在」，但没有一个是文件 ⇒ 解析失败（返回空串）。
  let none_is_file = fn(_p : String) { false }
  let got = which_with("docs", "C:\\tools", ";", true, none_is_file)
  assert_eq(got, "")
}

///|
/// **正向**：候选里只有 `.exe` 是文件时，解析到那一个（跳过同名目录形态）。
test "which_accepts_file_candidate" {
  let only_exe = fn(p : String) { p.has_suffix(".exe") }
  let got = which_with("moon", "C:\\tools", ";", true, only_exe)
  assert_eq(got, "C:\\tools\\moon.exe")
}

///|
/// **负路径**：原样路径不是文件时不能直接采信——必须继续沿 PATH 找。
/// 旧实现先 `path_exists(name)` 就返回，`docs` 这种同名目录当场命中。
test "which_does_not_trust_non_file_original_path" {
  let only_bin = fn(p : String) { p.has_suffix(".bin") }
  let got = which_with("tool", "/opt/bin", ":", false, only_bin)
  assert_eq(got, "")
  let hit = fn(p : String) { p == "/opt/bin/tool" }
  assert_eq(which_with("tool", "/opt/bin", ":", false, hit), "/opt/bin/tool")
}
