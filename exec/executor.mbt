///|
/// moon-acceptance / exec
///
/// 执行器层：**唯一允许 IO 的地方**。判定内核（`core`）不知道执行器存在，
/// 判定与执行因此分离——判定逻辑能被穷举测试，执行逻辑可独立替换。
///
/// 四类判据各有一个 `Executor` 实现。所有副作用经 `Io` 注入：真实实现在
/// `runtime*.mbt`（js 经 node FFI，native 经 `moonbitlang/x/fs`），测试用假实现。
/// 这样「四类执行器」本身是纯逻辑，可双后端穷举测试，而 IO 仍是可替换的一层。

///|
/// 执行器 trait。四类判据各实现一个；`run` 返回**证据**而非结论。
///
/// 契约：
/// - 实现**不得**吞掉失败：失败必须以 `ok = false` + `reason` 表达；
/// - 实现**不得**返回空 `observed` 却被上层当作通过——`observed` 为空即「缺证据」，
///   判定内核会把它判红（这是「无证据不判通过」纪律的执行侧保证）。
pub trait Executor {
  /// 执行一条判据，返回观察结果。
  fn run(Self, @core.CriterionSpec) -> @core.CriterionResult
}

///|
/// 命令执行结果。`started = false` 表示进程根本没起来（与「起来了但退出码非 0」区分）。
#derive(Eq, Debug)
pub(all) struct CommandOutcome {
  /// 进程是否成功拉起。
  started : Bool
  /// 退出码；未拉起时为 -1。
  exit_code : Int32
  /// 标准输出。
  stdout : String
  /// 标准错误。
  stderr : String
  /// 拉起失败时的错误消息。
  message : String
}

///|
/// HTTP 请求结果。`reached = false` 表示请求没到达对端（网络错误、无客户端等）。
#derive(Eq, Debug)
pub(all) struct HttpOutcome {
  /// 是否拿到响应。
  reached : Bool
  /// 状态码；未到达时为 0。
  status : Int32
  /// 响应体。
  body : String
  /// 未到达时的错误消息。
  message : String
}

///|
/// 文本文件读取结果。
#derive(Eq, Debug)
pub(all) struct FileText {
  /// 文件是否存在。
  exists : Bool
  /// 文件内容；不存在或读失败时为空串。
  text : String
  /// 读取失败时的错误消息。
  message : String
}

///|
/// 副作用端口。执行器只依赖它，不直接碰文件系统 / 进程 / 网络。
///
/// 用「函数字段」而非多方法 trait：注入方只需给一组函数，不必为每个后端
/// 写一整块 impl；测试也能用闭包就地拼出假端口。
pub(all) struct Io {
  /// 执行 argv 形态的命令（不经 shell）。
  cmd_fn : (Array[String], String) -> CommandOutcome
  /// 发起一次 HTTP GET。
  http_fn : (String) -> HttpOutcome
  /// 读取文本文件。
  read_fn : (String) -> FileText
  /// 判断路径是否存在。
  exists_fn : (String) -> Bool
  /// 计算文件的 sha256（小写 hex）；失败返回空串。
  sha_fn : (String) -> String
  /// 解析命令到可执行路径（PATH 查找或原样路径）；找不到返回空串。
  which_fn : (String) -> String
}

///|
/// 取字符串前 n 个字符（避免报告被超长输出淹没）。
///
/// **按字符截断，不按 UTF-16 单元**：`exact_view` 在切点落在代理对中间时会 panic
/// （命令 stdout 里带 emoji 时就会踩到），而截断是报告层的收尾动作——
/// 它不能把「证据摘一段」变成「CLI 崩掉」。
fn head(s : String, n : Int32) -> String {
  if s.length() <= n {
    return s
  }
  let mut out = ""
  let mut taken = 0
  for ch in s {
    if taken >= n {
      break
    }
    out = out + ch.to_string()
    taken = taken + 1
  }
  out
}

///|
/// 把多条失败原因连成人读文本。
fn reasons_text(reasons : Array[String]) -> String {
  let mut out = ""
  let mut first = true
  for r in reasons {
    if first {
      first = false
    } else {
      out = out + "；"
    }
    out = out + r
  }
  out
}

///|
/// `command` 判据执行器。
pub struct CommandExecutor {
  io : Io
}

///|
/// 构造命令执行器。
pub fn CommandExecutor::new(io : Io) -> CommandExecutor {
  { io, }
}

///|
pub impl Executor for CommandExecutor with fn run(
  self : CommandExecutor,
  spec : @core.CriterionSpec,
) -> @core.CriterionResult {
  if spec.command.length() == 0 {
    return @core.CriterionResult::{
      kind: @core.CriterionKind::Command,
      ok: false,
      observed: "not-run",
      summary: "",
      reason: "command 判据未给出 command",
    }
  }
  let outcome = (self.io.cmd_fn)(spec.command, spec.workdir)
  let reasons = []
  if !outcome.started {
    reasons.push("命令无法启动：" + outcome.message)
  } else if outcome.exit_code != spec.expect_exit {
    reasons.push(
      "退出码 " +
      outcome.exit_code.to_string() +
      " != 期望 " +
      spec.expect_exit.to_string(),
    )
  }
  if spec.stdout_contains != "" &&
    !outcome.stdout.contains(spec.stdout_contains) {
    reasons.push("stdout 不含期望片段：" + spec.stdout_contains)
  }
  if spec.artifact != "" && !(self.io.exists_fn)(spec.artifact) {
    reasons.push("期望产物不存在：" + spec.artifact)
  }
  @core.CriterionResult::{
    kind: @core.CriterionKind::Command,
    ok: reasons.length() == 0,
    observed: "exit=" + outcome.exit_code.to_string(),
    summary: head(outcome.stdout, 200),
    reason: reasons_text(reasons),
  }
}

///|
/// `file` 判据执行器。
pub struct FileExecutor {
  io : Io
}

///|
/// 构造文件执行器。
pub fn FileExecutor::new(io : Io) -> FileExecutor {
  { io, }
}

///|
pub impl Executor for FileExecutor with fn run(
  self : FileExecutor,
  spec : @core.CriterionSpec,
) -> @core.CriterionResult {
  if spec.path == "" {
    return @core.CriterionResult::{
      kind: @core.CriterionKind::File,
      ok: false,
      observed: "path-empty",
      summary: "",
      reason: "file 判据未给出 path",
    }
  }
  if !(self.io.exists_fn)(spec.path) {
    return @core.CriterionResult::{
      kind: @core.CriterionKind::File,
      ok: false,
      observed: "missing",
      summary: spec.path,
      reason: "文件不存在：" + spec.path,
    }
  }
  let reasons = []
  let mut observed = "exists"
  if spec.sha256 != "" {
    let actual = (self.io.sha_fn)(spec.path)
    observed = "sha256=" + head(actual, 16)
    if !actual.equal_ignore_ascii_case(spec.sha256) {
      reasons.push(
        "sha256 不匹配：期望 " + spec.sha256 + "，实际 " + actual,
      )
    }
  }
  if spec.matches != "" {
    let ft = (self.io.read_fn)(spec.path)
    if !ft.exists {
      reasons.push("无法读取文件内容：" + ft.message)
    } else if !ft.text.contains(spec.matches) {
      reasons.push("文件内容不含期望模式：" + spec.matches)
    }
  }
  @core.CriterionResult::{
    kind: @core.CriterionKind::File,
    ok: reasons.length() == 0,
    observed,
    summary: spec.path,
    reason: reasons_text(reasons),
  }
}

///|
/// `http` 判据执行器。
pub struct HttpExecutor {
  io : Io
}

///|
/// 构造 HTTP 执行器。
pub fn HttpExecutor::new(io : Io) -> HttpExecutor {
  { io, }
}

///|
pub impl Executor for HttpExecutor with fn run(
  self : HttpExecutor,
  spec : @core.CriterionSpec,
) -> @core.CriterionResult {
  if spec.url == "" {
    return @core.CriterionResult::{
      kind: @core.CriterionKind::Http,
      ok: false,
      observed: "url-empty",
      summary: "",
      reason: "http 判据未给出 url",
    }
  }
  let outcome = (self.io.http_fn)(spec.url)
  if !outcome.reached {
    return @core.CriterionResult::{
      kind: @core.CriterionKind::Http,
      ok: false,
      observed: "unreached",
      summary: spec.url,
      reason: "请求未到达端点：" + outcome.message,
    }
  }
  let reasons = []
  if outcome.status != spec.expect_status {
    reasons.push(
      "状态码 " +
      outcome.status.to_string() +
      " != 期望 " +
      spec.expect_status.to_string(),
    )
  }
  if spec.expect_field != "" && !outcome.body.contains(spec.expect_field) {
    reasons.push("响应体不含期望字段：" + spec.expect_field)
  }
  @core.CriterionResult::{
    kind: @core.CriterionKind::Http,
    ok: reasons.length() == 0,
    observed: "status=" + outcome.status.to_string(),
    summary: head(outcome.body, 200),
    reason: reasons_text(reasons),
  }
}

///|
/// 浮点比较的容差（规格 §4.4：同一输入两次判定必须一致）。
const METRIC_TOL : Double = 1.0e-9

///|
/// 从文本里抽第一个数值字面量（允许前后空白与其他字符）。
///
/// 先截出第一段「数值可能用到的字符」（数字 / `.` / 正负号 / `e` / `E`），
/// 再从右往左逐字符收缩直到能被 `parse_double` 吃下。这样：
/// - `version 1.2.3` 取到 `1.2`（旧实现把 `1.2.3` 整个当字面量，解析失败后
///   直接判「未找到数值」——明明有数，却报没有）；
/// - `1e5` 取到 `100000`（旧实现遇到 `e` 就断，静默取成 `1`）；
/// - `abc-5` 仍取 `-5`；纯符号串（`+` / `-` / `.`）返回 `None`。
fn first_number(text : String) -> Double? {
  let all : Array[Char] = []
  for ch in text {
    all.push(ch)
  }
  let total = all.length()
  let mut i = 0
  while i < total {
    // 跳过空白与其他字符，找到候选数值片的起点。
    let mut start = i
    while start < total &&
          !(all[start] >= '0' && all[start] <= '9') &&
          all[start] != '.' &&
          all[start] != '-' &&
          all[start] != '+' {
      start = start + 1
    }
    if start >= total {
      break
    }
    // 收集候选片：数字 / `.` / 正负号 / `e` / `E`。
    // 旧实现遇非数值字符即 `break` 并把已收集片段判死返回 None——
    // 文首一个孤立的 `-` / `+` / `.`（如 `build - ok\nscore: 42`）就让后续
    // 真正的数字再也扫描不到，与「允许前后空白与其他字符」的约定相反。
    // 这里每段候选片各自收缩解析，解析不出（只有孤立符号）就跳过该片继续扫。
    let chars : Array[Char] = []
    let mut j = start
    while j < total {
      let ch = all[j]
      let maybe_number = (ch >= '0' && ch <= '9') ||
        ch == '.' ||
        ch == '-' ||
        ch == '+' ||
        ch == 'e' ||
        ch == 'E'
      if maybe_number {
        chars.push(ch)
        j = j + 1
      } else {
        break
      }
    }
    let mut n = chars.length()
    while n > 0 {
      let mut cand = ""
      let mut k = 0
      while k < n {
        cand = cand + chars[k].to_string()
        k = k + 1
      }
      let parsed = Some(@string.parse_double(cand)) catch { _ => None }
      match parsed {
        Some(d) => return Some(d)
        None => n = n - 1
      }
    }
    i = j
  }
  None
}

///|
/// `metric` 判据执行器。取值来源 = `spec.path` 指向的文本文件（首个数值字面量）。
pub struct MetricExecutor {
  io : Io
}

///|
/// 构造指标执行器。
pub fn MetricExecutor::new(io : Io) -> MetricExecutor {
  { io, }
}

///|
pub impl Executor for MetricExecutor with fn run(
  self : MetricExecutor,
  spec : @core.CriterionSpec,
) -> @core.CriterionResult {
  if spec.path == "" {
    return @core.CriterionResult::{
      kind: @core.CriterionKind::Metric,
      ok: false,
      observed: "source-empty",
      summary: spec.metric,
      reason: "metric 判据未给出取值来源 path",
    }
  }
  let ft = (self.io.read_fn)(spec.path)
  if !ft.exists {
    return @core.CriterionResult::{
      kind: @core.CriterionKind::Metric,
      ok: false,
      observed: "source-missing",
      summary: spec.metric + " @ " + spec.path,
      reason: "指标来源不可读：" + ft.message,
    }
  }
  match first_number(ft.text) {
    None =>
      @core.CriterionResult::{
        kind: @core.CriterionKind::Metric,
        ok: false,
        observed: "no-number",
        summary: spec.metric + " @ " + spec.path,
        reason: "指标来源中未找到数值：" + spec.path,
      }
    Some(value) => {
      let ok = match spec.compare {
        @core.CompareOp::Gte => value + METRIC_TOL >= spec.threshold
        @core.CompareOp::Lte => value <= spec.threshold + METRIC_TOL
        @core.CompareOp::Eq => (value - spec.threshold).abs() <= METRIC_TOL
      }
      let op = match spec.compare {
        @core.CompareOp::Gte => ">="
        @core.CompareOp::Lte => "<="
        @core.CompareOp::Eq => "=="
      }
      @core.CriterionResult::{
        kind: @core.CriterionKind::Metric,
        ok,
        observed: spec.metric + "=" + value.to_string(),
        summary: head(ft.text.trim().to_owned(), 200),
        reason: if ok {
          ""
        } else {
          value.to_string() +
          " " +
          op +
          " " +
          spec.threshold.to_string() +
          " 不成立"
        },
      }
    }
  }
}

///|
/// `file-content` 判据执行器：检查文件内容包含 / 不包含指定片段。
pub struct FileContentExecutor {
  io : Io
}

///|
/// 构造文件内容执行器。
pub fn FileContentExecutor::new(io : Io) -> FileContentExecutor {
  { io, }
}

///|
pub impl Executor for FileContentExecutor with fn run(
  self : FileContentExecutor,
  spec : @core.CriterionSpec,
) -> @core.CriterionResult {
  if spec.path == "" {
    return @core.CriterionResult::{
      kind: @core.CriterionKind::FileContent,
      ok: false,
      observed: "path-empty",
      summary: "",
      reason: "file-content 判据未给出 path",
    }
  }
  if spec.contains == "" && spec.not_contains == "" {
    return @core.CriterionResult::{
      kind: @core.CriterionKind::FileContent,
      ok: false,
      observed: "assertion-empty",
      summary: spec.path,
      reason: "file-content 判据未给出 contains 或 not_contains",
    }
  }
  let ft = (self.io.read_fn)(spec.path)
  if !ft.exists {
    return @core.CriterionResult::{
      kind: @core.CriterionKind::FileContent,
      ok: false,
      observed: "missing",
      summary: spec.path,
      reason: "文件不存在或不可读：" + ft.message,
    }
  }
  let reasons = []
  if spec.contains != "" && !ft.text.contains(spec.contains) {
    reasons.push("文件内容不含期望片段：" + spec.contains)
  }
  if spec.not_contains != "" && ft.text.contains(spec.not_contains) {
    reasons.push("文件内容出现了禁止片段：" + spec.not_contains)
  }
  @core.CriterionResult::{
    kind: @core.CriterionKind::FileContent,
    ok: reasons.length() == 0,
    observed: "chars=" + ft.text.length().to_string(),
    summary: head(ft.text, 200),
    reason: reasons_text(reasons),
  }
}

///|
/// `command-exists` 判据执行器：命令能否被解析到可执行路径。
pub struct CommandExistsExecutor {
  io : Io
}

///|
/// 构造命令存在性执行器。
pub fn CommandExistsExecutor::new(io : Io) -> CommandExistsExecutor {
  { io, }
}

///|
pub impl Executor for CommandExistsExecutor with fn run(
  self : CommandExistsExecutor,
  spec : @core.CriterionSpec,
) -> @core.CriterionResult {
  if spec.program == "" {
    return @core.CriterionResult::{
      kind: @core.CriterionKind::CommandExists,
      ok: false,
      observed: "program-empty",
      summary: "",
      reason: "command-exists 判据未给出 program",
    }
  }
  let resolved = (self.io.which_fn)(spec.program)
  if resolved == "" {
    return @core.CriterionResult::{
      kind: @core.CriterionKind::CommandExists,
      ok: false,
      observed: "missing",
      summary: spec.program,
      reason: "命令不存在或不可执行：" + spec.program,
    }
  }
  @core.CriterionResult::{
    kind: @core.CriterionKind::CommandExists,
    ok: true,
    observed: "found=" + head(resolved, 120),
    summary: resolved,
    reason: "",
  }
}

///|
/// 点分路径取值。支持 `summary.passed`、`$.verdicts.0.status` 两种写法；
/// 数组段必须是整数下标。路径断链返回带原因的 `Err`（不静默降级成 null）。
fn json_lookup(root : @json.Json, path : String) -> Result[@json.Json, String] {
  let mut cur = root
  for seg in path.split(".") {
    let key = seg.to_owned()
    if key == "" || key == "$" {
      continue
    }
    match cur {
      @json.Json::Object(m) =>
        match m.get(key) {
          Some(v) => cur = v
          None => return Err("JSON 路径不存在：" + path)
        }
      @json.Json::Array(a) => {
        let idx = @string.parse_int(key) catch {
          _ => return Err("JSON 路径中的数组下标非法：" + key)
        }
        if idx < 0 || idx >= a.length() {
          return Err("JSON 数组下标越界：" + key)
        }
        cur = a[idx]
      }
      _ => return Err("JSON 路径在非容器处中断：" + path)
    }
  }
  Ok(cur)
}

///|
/// JSON 标量 → 文本；对象/数组返回 None（json-path 只比较标量）。
fn json_scalar_text(j : @json.Json) -> String? {
  match j {
    @json.Json::String(s) => Some(s)
    @json.Json::Number(d, ..) => Some(d.to_string())
    @json.Json::True => Some("true")
    @json.Json::False => Some("false")
    @json.Json::Null => Some("null")
    _ => None
  }
}

///|
/// `json-path` 判据执行器：读 JSON 文件，按点分路径取标量与期望值比较。
pub struct JsonPathExecutor {
  io : Io
}

///|
/// 构造 JSON 路径执行器。
pub fn JsonPathExecutor::new(io : Io) -> JsonPathExecutor {
  { io, }
}

///|
pub impl Executor for JsonPathExecutor with fn run(
  self : JsonPathExecutor,
  spec : @core.CriterionSpec,
) -> @core.CriterionResult {
  if spec.path == "" {
    return @core.CriterionResult::{
      kind: @core.CriterionKind::JsonPath,
      ok: false,
      observed: "path-empty",
      summary: spec.json_path,
      reason: "json-path 判据未给出 path",
    }
  }
  if spec.json_path == "" {
    return @core.CriterionResult::{
      kind: @core.CriterionKind::JsonPath,
      ok: false,
      observed: "json-path-empty",
      summary: spec.path,
      reason: "json-path 判据未给出 json_path",
    }
  }
  let ft = (self.io.read_fn)(spec.path)
  if !ft.exists {
    return @core.CriterionResult::{
      kind: @core.CriterionKind::JsonPath,
      ok: false,
      observed: "source-missing",
      summary: spec.path,
      reason: "JSON 源不可读：" + ft.message,
    }
  }
  let parsed = @json.parse(ft.text) catch {
    _ =>
      return @core.CriterionResult::{
        kind: @core.CriterionKind::JsonPath,
        ok: false,
        observed: "invalid-json",
        summary: head(ft.text, 200),
        reason: "JSON 解析失败：" + spec.path,
      }
  }
  let node = match json_lookup(parsed, spec.json_path) {
    Ok(v) => v
    Err(msg) =>
      return @core.CriterionResult::{
        kind: @core.CriterionKind::JsonPath,
        ok: false,
        observed: "path-missing",
        summary: spec.json_path,
        reason: msg,
      }
  }
  let actual = match json_scalar_text(node) {
    Some(s) => s
    None =>
      return @core.CriterionResult::{
        kind: @core.CriterionKind::JsonPath,
        ok: false,
        observed: "non-scalar",
        summary: spec.json_path,
        reason: "JSON 路径值不是标量：" + spec.json_path,
      }
  }
  let ok = actual == spec.expect_value
  @core.CriterionResult::{
    kind: @core.CriterionKind::JsonPath,
    ok,
    observed: spec.json_path + "=" + actual,
    summary: head(ft.text, 200),
    reason: if ok {
      ""
    } else {
      "值不匹配：期望 " + spec.expect_value + "，实际 " + actual
    },
  }
}

///|
/// 通过 trait 约束调用执行器（trait 实现不能直接当固有方法调用，需经泛型约束）。
pub fn[T : Executor] invoke(
  executor : T,
  spec : @core.CriterionSpec,
) -> @core.CriterionResult {
  executor.run(spec)
}

///|
/// 按判据种类选出对应执行器并跑一条判据。
///
/// 新增判据种类时这里必须同步（编译器会因 match 不竭尽而报错——这是故意的）。
pub fn run_one(io : Io, criterion : @core.Criterion) -> @core.CriterionResult {
  match criterion.spec.kind {
    @core.CriterionKind::Command =>
      invoke(CommandExecutor::new(io), criterion.spec)
    @core.CriterionKind::File => invoke(FileExecutor::new(io), criterion.spec)
    @core.CriterionKind::Http => invoke(HttpExecutor::new(io), criterion.spec)
    @core.CriterionKind::Metric =>
      invoke(MetricExecutor::new(io), criterion.spec)
    @core.CriterionKind::FileContent =>
      invoke(FileContentExecutor::new(io), criterion.spec)
    @core.CriterionKind::CommandExists =>
      invoke(CommandExistsExecutor::new(io), criterion.spec)
    @core.CriterionKind::JsonPath =>
      invoke(JsonPathExecutor::new(io), criterion.spec)
  }
}

///|
/// 跑一份契约里的全部验收项，返回「判据 id → 执行结果」。
pub fn run_all(
  io : Io,
  contract : @core.Contract,
) -> Map[String, @core.CriterionResult] {
  run_all_skipping(io, contract, Set([], capacity=0))
}

///|
/// 跑一份契约里的全部验收项，**跳过 `skipped` 里登记的 id**。
///
/// 跳过是「本条在当前环境不适用」：既不该执行判据（命令会被拉起、文件会被读取，
/// 副作用真实发生），也不该产生证据——跳过不是「有证据的通过」。
/// 因此这里直接跳过，而不是「跑一遍再把结论改写成 skip」：契约说不需要判的东西，
/// 就不该在验收机上真的产生副作用。
pub fn run_all_skipping(
  io : Io,
  contract : @core.Contract,
  skipped : Set[String],
) -> Map[String, @core.CriterionResult] {
  let results : Map[String, @core.CriterionResult] = Map([])
  for c in contract.criteria {
    if skipped.contains(c.id) {
      continue
    }
    results[c.id] = run_one(io, c)
  }
  results
}
