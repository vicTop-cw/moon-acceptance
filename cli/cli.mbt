///|
/// moon-acceptance / cli
///
/// 命令行入口。三个子命令：`check` / `explain` / `coverage`。
///
/// **退出码是契约的一部分**（见 `docs/contract-dsl-spec.md` §8）：
/// CI 靠它决定门禁红绿，语义不能改。

///|
/// CLI 子命令。
#derive(Eq, Debug)
pub enum Command {
  /// 跑一份契约，产出判定结论与报告。
  Check(String)
  /// 解释单条验收项的判定理由与证据。
  Explain(String, String)
  /// 查验收项覆盖率。
  Coverage(String)
  /// 输出版本用法（`--help` / `-h` / `help`）。
  ///
  /// 帮助是一个**独立出口**而不是参数错误：此前 `--help` 报「缺少子命令」并以
  /// 退出码 3 结束——想查用法的用户拿到的是一条错误，而且没有任何线索指向
  /// 「用法」在哪儿。帮助请求优先于其余参数校验（`check --help` 也打印用法），
  /// 这一条写在规格 §8。
  Help
}

///|
/// 参数里是否出现了帮助请求。
///
/// 两条判定口径，刻意分开：
/// - `--help` / `-h` **任何位置**都成立（它是旗标，不是位置参数）；
/// - 裸词 `help` 只在它占据**首位置参数**（子命令槽位）时成立——否则
///   `check help` 这种「契约文件恰好叫 help」的调用会被悄悄改成打印用法。
pub fn wants_help(args : Array[String]) -> Bool {
  for a in args {
    if a == "--help" || a == "-h" {
      return true
    }
  }
  let pos = positionals(args)
  pos.length() > 0 && pos[0] == "help"
}

///|
/// 用法文本（帮助出口的全文）。写给两类人：第一次用的用户看子命令形状，
/// 已用过的用户查退出码——退出码是契约的一部分，不该只藏在规格文件里。
pub fn help_text() -> String {
  "moon-acceptance · 交付验收契约与证据判定引擎\n" +
  "\n" +
  "用法：\n" +
  "  check <contract> [--format json|markdown|junit] [--emit-omega [path]]\n" +
  "  explain <contract> <id>\n" +
  "  coverage <contract>\n" +
  "  help | --help | -h            输出本用法\n" +
  "\n" +
  "--format 缺省 json；json / junit / xml 时 stdout 只放报告正文，诊断走 stderr。\n" +
  "退出码：0 通过｜1 有 blocker 失败｜2 验收项 id 不存在｜3 契约或参数非法｜4 证据链断裂。\n"
}

///|
/// 取出位置参数：跳过成对旗标（`--format` + 取值）与 `--emit-omega` 的可选取值。
///
/// 返回值**含子命令**，顺序与原参数一致——子命令本身就是第一个位置参数，
/// 只跳过旗标与旗标取值。
///
/// **旗标与位置参数的位置无关**：`check --format markdown c.yaml` 与
/// `check c.yaml --format markdown` 必须解析成同一条命令。此前按 `args[1]`
/// 取路径，旗标前置时会把 `--format` 当成契约路径，报「契约文件不存在：--format」。
pub fn positionals(args : Array[String]) -> Array[String] {
  let out = []
  let mut i = 0
  while i < args.length() {
    let a = args[i]
    if a == "--format" {
      i = i + 2
      continue
    }
    if a == "--emit-omega" {
      // `--emit-omega` 的取值可省略（省略即输出到 stdout）；
      // 后随非旗标 token 一律视为它的输出路径。
      if i + 1 < args.length() && !args[i + 1].has_prefix("--") {
        i = i + 2
      } else {
        i = i + 1
      }
      continue
    }
    if !a.has_prefix("--") {
      out.push(a)
    }
    i = i + 1
  }
  out
}

///|
/// 解析命令行参数。**未知旗标即报错**——不做静默忽略，
/// 否则用户拼错参数却以为跑成功了。
pub fn parse_args(args : Array[String]) -> Result[Command, String] {
  // 帮助优先于一切参数校验：`--help` 是个出口，不该因为别的参数不合法而报错。
  if wants_help(args) {
    return Ok(Command::Help)
  }
  let pos = positionals(args)
  if pos.length() == 0 {
    return Err(
      "缺少子命令；可用子命令：check / explain / coverage（用 --help 查看用法）",
    )
  }
  let sub = pos[0]
  match sub {
    "check" =>
      if pos.length() < 2 {
        Err("check 需要契约文件路径")
      } else {
        Ok(Command::Check(pos[1]))
      }
    "explain" =>
      if pos.length() < 3 {
        Err("explain 需要契约文件路径与验收项 id")
      } else {
        Ok(Command::Explain(pos[1], pos[2]))
      }
    "coverage" =>
      if pos.length() < 2 {
        Err("coverage 需要契约文件路径")
      } else {
        Ok(Command::Coverage(pos[1]))
      }
    other =>
      Err(
        "未知子命令：" +
        other +
        "；可用子命令：check / explain / coverage",
      )
  }
}

///|
/// 覆盖率的展示文本。
pub fn format_coverage(result : @core.RunResult) -> String {
  let base = "覆盖率：判定 " +
    result.coverage.judged.to_string() +
    " / 总数 " +
    result.coverage.total.to_string() +
    "｜豁免 " +
    result.coverage.waived.to_string()
  // P2：覆盖矩阵——只列非零判据种类（人读摘要；明细走 report 层 JSON kind_counts）
  let matrix = kind_count_summary(result.coverage.kind_counts)
  if matrix == "" {
    base + "\n"
  } else {
    base + "｜判据种类 " + matrix + "\n"
  }
}

///|
/// coverage.kind_counts → `"command×2 file×1"` 摘要串（只列非零项；全零返回空串）。
/// 索引顺序同 core.kind_index（Command=0 / File=1 / Http=2 / Metric=3 /
/// FileContent=4 / CommandExists=5 / JsonPath=6）。
fn kind_count_summary(kind_counts : Array[Int32]) -> String {
  let parts : Array[String] = []
  let mut i : Int32 = 0
  while i < kind_counts.length() {
    if kind_counts[i] > 0 {
      let name = match i {
        0 => "command"
        1 => "file"
        2 => "http"
        3 => "metric"
        4 => "file-content"
        5 => "command-exists"
        6 => "json-path"
        _ => ""
      }
      if name != "" {
        parts.push(name + "×" + kind_counts[i].to_string())
      }
    }
    i = i + 1
  }
  join_str(parts, " ")
}

///|
/// 字符串数组连接（cli 内联，不依赖 report 层）。
fn join_str(items : Array[String], sep : String) -> String {
  let mut out = ""
  let mut i : Int32 = 0
  while i < items.length() {
    if i > 0 {
      out = out + sep
    }
    out = out + items[i]
    i = i + 1
  }
  out
}

///|
/// 覆盖率明细报告（Markdown 表格）：判定数 / 总数 / 豁免数。
///
/// 固定形状，便于 CI 日志直接摘取；由 `check` 在判定报告之后输出。
pub fn format_coverage_report(result : @core.RunResult) -> String {
  let c = result.coverage
  "## 覆盖率\n\n" +
  "| 指标 | 数值 |\n" +
  "| --- | --- |\n" +
  "| 判定数 | " +
  c.judged.to_string() +
  " |\n" +
  "| 总数 | " +
  c.total.to_string() +
  " |\n" +
  "| 豁免数 | " +
  c.waived.to_string() +
  " |\n"
}

///|
/// 判定结论的展示文本（人读摘要）。
pub fn format_summary(result : @core.RunResult) -> String {
  let s = result.summary
  "契约：" +
  result.contract_name +
  "｜pass=" +
  s.passed.to_string() +
  " fail=" +
  s.failed.to_string() +
  " skip=" +
  s.skipped.to_string() +
  " waived=" +
  s.waived.to_string() +
  "｜阻断失败=" +
  (if s.has_blocker { "是" } else { "否" }) +
  "\n"
}

///|
/// 单条验收项的解释文本。
pub fn format_explain(
  result : @core.RunResult,
  id : String,
) -> Result[String, String] {
  for v in result.verdicts {
    if v.id == id {
      let status = match v.status {
        @core.VerdictStatus::Pass => "pass"
        @core.VerdictStatus::Fail => "fail"
        @core.VerdictStatus::Skip => "skip"
        @core.VerdictStatus::Waived => "waived"
      }
      let waived_note = if v.status == @core.VerdictStatus::Waived &&
        v.waived_at != "" {
        "｜豁免至=" + v.waived_at
      } else {
        ""
      }
      return Ok(
        "验收项 " +
        id +
        "｜结论=" +
        status +
        "｜理由=" +
        v.reason +
        "｜证据=" +
        (if v.evidence_id == "" { "-" } else { v.evidence_id }) +
        waived_note +
        "\n",
      )
    }
  }
  Err("契约中没有验收项：" + id)
}

///|
/// 支持的旗标。未知旗标即报错——与 `parse_args` 对未知子命令的口径一致。
fn known_flags() -> Array[String] {
  ["--format", "--emit-omega"]
}

///|
/// 支持的报告格式（含别名）。
fn known_formats() -> Array[String] {
  ["json", "markdown", "md", "junit", "xml"]
}

///|
/// 校验旗标：任何以 `--` 开头但不在已知集合里的参数都报错，
/// 避免用户拼错 `--formt` 却以为格式生效了。
///
/// 同一个旗标出现多次同样报错：`--format json --format markdown` 里
/// 只有一个生效，另一个被静默丢弃，用户看到的格式与参数表不一致。
pub fn validate_flags(args : Array[String]) -> Result[Unit, String] {
  for a in args {
    if a.has_prefix("--") {
      let mut known = false
      for k in known_flags() {
        if a == k {
          known = true
        }
      }
      if !known {
        return Err(
          "未知旗标：" + a + "；可用旗标：--format / --emit-omega",
        )
      }
      let mut seen = 0
      for b in args {
        if b == a {
          seen = seen + 1
        }
      }
      if seen > 1 {
        return Err(
          "重复旗标：" + a + "；每个旗标只允许出现一次",
        )
      }
    }
  }
  Ok(())
}

///|
/// 每个子命令允许的旗标集合。空数组表示该子命令不接受任何 `--` 旗标。
fn allowed_flags(command : Command) -> Array[String] {
  match command {
    Command::Check(_) => ["--format", "--emit-omega"]
    Command::Explain(_, _) => []
    Command::Coverage(_) => []
    // 帮助分支在 `dispatch` 最前面短路，不会走到旗标校验。
    Command::Help => []
  }
}

///|
/// 按子命令校验旗标：**该子命令用不上的旗标同样报错**，
/// 否则 `explain --format yaml` 会被静默忽略，用户以为格式生效了。
pub fn validate_flags_for(
  command : Command,
  args : Array[String],
) -> Result[Unit, String] {
  match validate_flags(args) {
    Err(msg) => Err(msg)
    Ok(_) => {
      let allowed = allowed_flags(command)
      for a in args {
        if a.has_prefix("--") {
          let mut ok = false
          for k in allowed {
            if a == k {
              ok = true
            }
          }
          if !ok {
            return Err("该子命令不接受旗标：" + a)
          }
        }
      }
      Ok(())
    }
  }
}

///|
/// 解析 `--format`：缺值、未知值都报错（不静默回落 JSON）。
///
/// 未给该旗标时返回默认 `json`（与规格 §8 一致）。
pub fn parse_format(args : Array[String]) -> Result[String, String] {
  let mut i = 0
  while i < args.length() {
    if args[i] == "--format" {
      if i + 1 >= args.length() {
        return Err(
          "--format 缺少取值；可用格式：json / markdown / junit",
        )
      }
      let value = args[i + 1]
      let mut known = false
      for f in known_formats() {
        if value == f {
          known = true
        }
      }
      if !known {
        return Err(
          "未知报告格式：" +
          value +
          "；可用格式：json / markdown / junit",
        )
      }
      return Ok(value)
    }
    i = i + 1
  }
  Ok("json")
}

///|
/// 证据链断链报告：无断链返回空串，有则逐条点名（一次报清）。
///
/// 断链即判定不成立——「证据优先」要求结论能回到原始观察值，
/// 链条断了就无法回溯，即便某条 `status` 是 pass。
pub fn format_chain_report(problems : Array[String]) -> String {
  if problems.length() == 0 {
    return ""
  }
  let mut text = "证据链断链 " +
    problems.length().to_string() +
    " 处：\n"
  for p in problems {
    text = text + "  - " + p + "\n"
  }
  text
}

///|
/// 从参数里取某个旗标的值（如 `--format markdown`）。
fn arg_value(args : Array[String], flag : String) -> String? {
  let mut i = 0
  while i + 1 < args.length() {
    if args[i] == flag {
      let next = args[i + 1]
      if next == "--format" || next == "--emit-omega" {
        return None
      }
      return Some(next)
    }
    i = i + 1
  }
  None
}

///|
/// 旗标是否出现（不带值也认，如单独 `--emit-omega` 输出到 stdout）。
fn has_flag(args : Array[String], flag : String) -> Bool {
  for a in args {
    if a == flag {
      return true
    }
  }
  false
}

///|
/// 追加一行到文件：先读旧内容再整体写回，**绝不截断既有行**（只写不删）。
///
/// **既有内容末行没有换行时必须补一个分隔符**：直接拼会写成
/// `{"prev":1}{"schema":…}`——两个 JSON 对象黏在同一行，整份 JSONL 从此
/// 两行都读不回来（既有语料不是本工具写的、或别人手写过末尾无换行，都会踩到）。
/// 「追加一行」是语料可解析的前提，不是排版偏好。
fn append_line(path : String, line : String) -> Result[Unit, String] {
  let mut existing = ""
  if @fs.path_exists(path) {
    try {
      existing = @fs.read_file_to_string(path)
    } catch {
      _ => return Err("Omega 语料读取失败：" + path)
    }
  }
  let sep = if existing != "" && !existing.has_suffix("\n") { "\n" } else { "" }
  @fs.write_string_to_file(path, existing + sep + line + "\n") catch {
    _ => return Err("Omega 语料写入失败：" + path)
  }
  Ok(())
}

///|
/// 读契约文件并解析。读失败与解析失败都带原因返回。
fn load_contract(path : String) -> Result[@core.Contract, String] {
  if !@fs.path_exists(path) {
    return Err("契约文件不存在：" + path)
  }
  let text = @fs.read_file_to_string(path) catch {
    _ => return Err("契约文件读取失败：" + path)
  }
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Ok(c) => Ok(c)
    @contract.ParseOutcome::Err(e) => Err(e.message)
  }
}

///|
/// 校验契约结构：违规时打印**全部**问题并返回 false（一次报清，不逐条挤牙膏）。
///
/// `machine = true` 时清单走 stderr：机器可读格式的 stdout 只放报告正文。
fn contract_ok(contract : @core.Contract, machine : Bool) -> Bool {
  let problems = @contract.validate(contract)
  if problems.length() == 0 {
    return true
  }
  emit_human(machine, "契约校验失败：")
  for p in problems {
    emit_human(machine, "  - " + p)
  }
  false
}

///|
/// 契约里登记了豁免（expires 与 waiver_reason 成对给出）的验收项。
fn collect_waivers(contract : @core.Contract) -> Map[String, Bool] {
  let waivers : Map[String, Bool] = Map([])
  for c in contract.criteria {
    if c.expires != "" && c.waiver_reason != "" {
      waivers[c.id] = true
    }
  }
  waivers
}

///|
/// P5-5：契约里最晚的豁免到期日（`expires` 最大值，ISO-8601 字典序即时间序）。
///
/// 非时钟纪律（与 `waived_at`/`stale_ids` 同）：CLI 不读系统时钟，参考时刻
/// 取契约自身的 `expires` 最大值——证据比最晚豁免到期日还旧 ⇒ 可能过期，
/// 供人读摘要点名（`stale_ids` 的 CLI 接入点）。无豁免（全空 expires）
/// 返回空串 ⇒ 调用方跳过时效摘要（无参考时刻不臆造）。
fn collect_max_expires(contract : @core.Contract) -> String {
  let mut max_exp = ""
  for c in contract.criteria {
    if c.expires != "" && c.expires > max_exp {
      max_exp = c.expires
    }
  }
  max_exp
}

///|
/// 契约里登记了显式跳过（`skip: true`）的验收项 id 集合。
///
/// 跳过项**不执行**（见 `@exec.run_all_skipping`），因此也没有证据；
/// 判定内核拿到这个集合后把它们的结论写成 `skip`，不计 pass / waived / fail。
fn collect_skips(contract : @core.Contract) -> Set[String] {
  let skips = Set([], capacity=0)
  for c in contract.criteria {
    if c.skip {
      skips.insert(c.id)
    }
  }
  skips
}

///|
/// 把逐条执行结果落成证据集合（证据只写不删；判定从证据推导）。
///
/// `observed_at` 由 CLI 留空：判定内核不读时钟，CLI 也不注入时间，
/// 保证同一份契约 + 同一份观察值得到逐字节相同的报告。
fn evidence_of(
  contract : @core.Contract,
  results : Map[String, @core.CriterionResult],
) -> Result[@evidence.EvidenceStore, String] {
  let store = @evidence.EvidenceStore::new()
  for c in contract.criteria {
    match results.get(c.id) {
      Some(r) =>
        match
          store.append_unique(@evidence.Evidence::{
            id: c.id + "@" + r.observed,
            contract_name: contract.name,
            criterion_id: c.id,
            kind: r.kind,
            raw: r.summary,
            summary: r.observed,
            digest: "",
            observed_at: "",
          }) {
          Ok(_) => ()
          Err(msg) => return Err(msg)
        }
      None => ()
    }
  }
  Ok(store)
}

///|
/// 按 `--format` 选报告格式并渲染（默认 JSON，与规格 §8 一致）。
///
/// `chain_problems` 只进 JSON 报告字段（机器侧要读得到断链明细）；
/// Markdown / JUnit 由 CLI 另行输出人读断链报告。
fn render_chosen(
  result : @core.RunResult,
  format : String,
  chain_problems : Array[String],
) -> String {
  match format {
    "markdown" | "md" => @report.to_markdown(result)
    "junit" | "xml" => @report.to_junit_xml(result)
    _ => @report.to_json_with_chain(result, chain_problems)
  }
}

///|
/// 机器可读格式（stdout 只允许出现报告正文）。
///
/// `json` / `junit` / `xml` 会被 CI 直接重定向成文件或喂给解析器，
/// 混入人读摘要就会得到半截文档（`junit` 尤其致命：尾部多一行就不是合法 XML）。
pub fn is_machine_format(format : String) -> Bool {
  match format {
    "json" | "junit" | "xml" => true
    _ => false
  }
}

///|
/// 输出一行辅助信息：机器格式走 stderr，人读格式（markdown）留在 stdout。
fn emit_human(machine : Bool, text : String) -> Unit {
  if machine {
    eprintln(text)
  } else {
    println(text)
  }
}

///|
/// 机器可读格式下 stdout 只放报告正文，Omega 语料不能也挤到 stdout。
///
/// `--format json|junit|xml` 且 `--emit-omega` 未给路径时，若把语料打到 stdout，
/// 重定向得到的就是「报告正文 + 一行语料」的两截文档（默认格式就是 json，
/// 因此这是默认路径上的坑）。此时必须显式给输出路径。
pub fn omega_may_use_stdout(format : String) -> Bool {
  !is_machine_format(format)
}

///|
/// 校验 `--emit-omega` 的输出目的地：机器可读格式下必须显式给路径。
///
/// **在跑契约之前校验**——否则报告正文已经写到 stdout 才发现参数不合法，
/// 那条错误信息自己又把 stdout 弄脏了（正是本校验要避免的形状）。
pub fn validate_omega_stdout(
  format : String,
  emit : Bool,
  has_path : Bool,
) -> Result[Unit, String] {
  if emit && !has_path && !omega_may_use_stdout(format) {
    return Err(
      "--format " +
      format +
      " 时 --emit-omega 必须给出输出路径（机器可读格式的 stdout 只放报告正文）",
    )
  }
  Ok(())
}

///|
/// 该子命令期望的位置参数个数（不含子命令本身与旗标取值）。
fn expected_positionals(command : Command) -> Int32 {
  match command {
    Command::Check(_) => 1
    Command::Explain(_, _) => 2
    Command::Coverage(_) => 1
    Command::Help => 0
  }
}

///|
/// 数位置参数：跳过子命令、成对旗标（`--format` + 取值）与 `--emit-omega` 的
/// 可选取值。**旗标取值不算位置参数**，否则 `--format markdown` 会被误计成多余参数。
///
/// 与 `positionals` 同源（后者是唯一实现），两处口径不会漂移。
pub fn count_positionals(args : Array[String]) -> Int32 {
  let pos = positionals(args)
  if pos.length() == 0 {
    0
  } else {
    pos.length() - 1
  }
}

///|
/// 校验位置参数个数：多给的参数一律报错，不做静默忽略。
///
/// 与旗标校验同口径——`check a.yaml b.yaml` 过去只跑 `a.yaml`，用户以为两份都跑了。
pub fn validate_positionals(
  command : Command,
  args : Array[String],
) -> Result[Unit, String] {
  let expected = expected_positionals(command)
  let actual = count_positionals(args)
  if actual == expected {
    return Ok(())
  }
  if actual < expected {
    return Err(
      "位置参数不足：期望 " +
      expected.to_string() +
      " 个，实际 " +
      actual.to_string() +
      " 个",
    )
  }
  Err(
    "多余的位置参数：期望 " +
    expected.to_string() +
    " 个，实际 " +
    actual.to_string() +
    " 个；请检查是否多写了文件路径",
  )
}

///|
/// 运行前的错误该走哪个流：机器可读格式下走 stderr，人读格式下走 stdout。
///
/// 与 `emit_human` 同一口径——`check --format json` 的 stdout 必须是**空**或
/// 一份完整 JSON，不能因为参数/契约错误先吐一行中文再吞回去（重定向得到的就是
/// 非空且不可解析的文件，CI 分不清「报告坏了」还是「参数错了」）。
pub fn error_goes_to_stderr(format : String) -> Bool {
  is_machine_format(format)
}

///|
/// 由参数推断「运行前错误该走哪个流」。
///
/// 用于**参数解析本身失败**的路径（缺少子命令、未知子命令、位置参数不足）：
/// 此时 `dispatch` 还没跑，但 `--format` 可能已经写明是机器可读格式。直接把中文
/// 错误打到 stdout，`check --format json` 的 stdout 就变成「非空且不可解析」——
/// 与 §8「运行前的错误同样分流」相反，CI 分不清是报告坏了还是参数错了。
/// 格式本身解析不出（未知格式）时按人读处理，与 `dispatch` 同口径。
pub fn machine_for_args(args : Array[String]) -> Bool {
  match parse_format(args) {
    Ok(f) => error_goes_to_stderr(f)
    Err(_) => false
  }
}

///|
/// 执行一条子命令，返回进程退出码（退出码是契约的一部分，见规格 §8）。
fn dispatch(command : Command, args : Array[String]) -> Int32 {
  // 帮助是最先判的分支：`--help` 是出口，不该被「未知旗标 / 多余位置参数」
  // 这类校验拦住（`check --help` 也要能出用法）。帮助走 stdout、退出码 0。
  match command {
    Command::Help => {
      println(help_text())
      return 0
    }
    _ => ()
  }
  // 参数非法时也要守 stdout 洁净：能解析出格式就按格式分流，解析不出
  // （未知格式）说明用户本就没指定机器格式，按人读处理。
  let machine = machine_for_args(args)
  match validate_flags_for(command, args) {
    Ok(_) => ()
    Err(msg) => {
      emit_human(machine, "错误：" + msg)
      return 3
    }
  }
  match validate_positionals(command, args) {
    Ok(_) => ()
    Err(msg) => {
      emit_human(machine, "错误：" + msg)
      return 3
    }
  }
  match command {
    Command::Check(path) => {
      let format = match parse_format(args) {
        Ok(f) => f
        Err(msg) => {
          emit_human(machine, "错误：" + msg)
          return 3
        }
      }
      match
        validate_omega_stdout(
          format,
          has_flag(args, "--emit-omega"),
          arg_value(args, "--emit-omega") is Some(_),
        ) {
        Ok(_) => ()
        Err(msg) => {
          // 参数错误也要守 stdout 洁净：机器可读格式下这条诊断走 stderr。
          emit_human(is_machine_format(format), "错误：" + msg)
          return 3
        }
      }
      let contract = match load_contract(path) {
        Ok(c) => c
        Err(msg) => {
          emit_human(machine, "错误：" + msg)
          return 3
        }
      }
      if !contract_ok(contract, machine) {
        return 3
      }
      let skips = collect_skips(contract)
      let results = @exec.run_all_skipping(@exec.real_io(), contract, skips)
      let store = match evidence_of(contract, results) {
        Ok(s) => s
        Err(msg) => {
          emit_human(machine, "错误：" + msg)
          return 3
        }
      }
      let result = @core.judge(
        contract,
        results,
        collect_waivers(contract),
        skips,
      )
      // 先算断链再渲染：JSON 报告要把明细带进 `chain_problems` 字段，
      // 机器侧才能不开 stderr 也知道红在哪。
      let chain = store.verify_chain(contract, results)
      println(render_chosen(result, format, chain))
      let machine = is_machine_format(format)
      emit_human(
        machine,
        "证据记录 " +
        store.count().to_string() +
        " 条｜覆盖率 " +
        result.coverage.judged.to_string() +
        "/" +
        result.coverage.total.to_string() +
        "｜豁免 " +
        result.coverage.waived.to_string(),
      )
      // P5-5：证据时效摘要——非时钟，参考时刻取契约最晚豁免到期日（max_expires）。
      // 无豁免（max_expires 空）⇒ 跳过（无参考时刻不臆造）；有过期证据 ⇒ 点名。
      let max_exp = collect_max_expires(contract)
      if max_exp != "" {
        let stale = store.stale_ids(max_exp)
        if stale.length() > 0 {
          emit_human(
            machine,
            "证据时效：≤" +
            max_exp +
            " 有 " +
            stale.length().to_string() +
            " 条可能过期（" +
            join_str(stale, ",") +
            "）——供人工复核",
          )
        }
      }
      // Markdown 报告正文已经带「## 覆盖率」表（与 format_coverage_report 同形状），
      // 人读格式不再重复输出；机器格式把覆盖率明细作为诊断信息走 stderr。
      if machine {
        eprintln(format_coverage_report(result))
      }
      if chain.length() > 0 {
        emit_human(machine, format_chain_report(chain))
        return 4
      }
      if has_flag(args, "--emit-omega") {
        let corpus = @report.to_omega_json(result, contract, path)
        match arg_value(args, "--emit-omega") {
          Some(out_path) =>
            match append_line(out_path, corpus) {
              Ok(_) =>
                emit_human(machine, "Omega 语料已追加：" + out_path)
              Err(msg) => {
                emit_human(machine, "错误：" + msg)
                return 3
              }
            }
          None => println(corpus)
        }
      }
      if result.summary.has_blocker {
        1
      } else {
        0
      }
    }
    Command::Explain(path, id) => {
      let contract = match load_contract(path) {
        Ok(c) => c
        Err(msg) => {
          println("错误：" + msg)
          return 3
        }
      }
      if !contract_ok(contract, false) {
        return 3
      }
      let skips = collect_skips(contract)
      let results = @exec.run_all_skipping(@exec.real_io(), contract, skips)
      let result = @core.judge(
        contract,
        results,
        collect_waivers(contract),
        skips,
      )
      match format_explain(result, id) {
        Ok(text) => {
          println(text)
          0
        }
        Err(msg) => {
          println("错误：" + msg)
          2
        }
      }
    }
    Command::Coverage(path) => {
      let contract = match load_contract(path) {
        Ok(c) => c
        Err(msg) => {
          println("错误：" + msg)
          return 3
        }
      }
      if !contract_ok(contract, false) {
        return 3
      }
      let skips = collect_skips(contract)
      let results = @exec.run_all_skipping(@exec.real_io(), contract, skips)
      let result = @core.judge(
        contract,
        results,
        collect_waivers(contract),
        skips,
      )
      println(format_coverage(result))
      0
    }
    // 上面已短路；留这一支只为穷尽（新增子命令时编译器会提醒这里要补）。
    Command::Help => 0
  }
}

///|
/// 从进程原始 argv 里剥掉运行时前缀，返回**用户参数**。
///
/// js 后端是 `node <cli.js> <用户参数…>`，native 后端是 `<cli 可执行文件> <用户参数…>`。
/// 只剥这两段，**不按已知子命令截断**——此前从第一个已知子命令开始取参数，
/// 造成两个真实缺陷：`--format markdown check c.yaml` 的旗标被静默丢弃（格式仍是
/// 默认 json），`chek c.yaml` 报「缺少子命令」而不是「未知子命令」。
/// 参数原样交给 `parse_args` / `positionals`，旗标与位置参数的位置无关由后者负责。
pub fn user_args(args : Array[String]) -> Array[String] {
  let out = []
  if args.length() == 0 {
    return out
  }
  let mut i = 1
  if i < args.length() &&
    (args[i].has_suffix(".js") || args[i].has_suffix(".mjs")) {
    i = i + 1
  }
  while i < args.length() {
    out.push(args[i])
    i = i + 1
  }
  out
}

///|
/// 命令行入口。
///
/// 用法：
/// - `check <contract> [--format json|markdown|junit] [--emit-omega [path]]`
/// - `explain <contract> <id>`
/// - `coverage <contract>`
/// - `help` / `--help` / `-h`（全文见 `help_text`）
fn main {
  let args = user_args(@env.args())
  let command = match parse_args(args) {
    Ok(c) => c
    Err(msg) => {
      emit_human(machine_for_args(args), "错误：" + msg)
      @env.exit(3)
      return
    }
  }
  let code = dispatch(command, args)
  if code != 0 {
    @env.exit(code)
  }
}
