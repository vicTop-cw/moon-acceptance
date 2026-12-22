///|
/// moon-acceptance / report
///
/// 报告层：JSON（机器消费）+ Markdown（人读）+ JUnit XML（CI 消费）。
///
/// **三种格式来自同一份判定结果，不重复计算**——这是本层的核心纪律：
/// 报告层不做任何判定，只做渲染。判定逻辑只在 `core`。

///|
/// 渲染为 JSON 字符串（无证据链诊断）。
///
/// 证据链断链的机器可读面走 `to_json_with_chain`；本函数等价于「无断链」。
pub fn to_json(result : @core.RunResult) -> String {
  to_json_with_chain(result, [])
}

///|
/// 渲染为 JSON 字符串，并把证据链断链问题一并写进 `chain_problems` 字段。
///
/// 为什么必须进字段：退出去 4 只告诉 CI「这次红了」，说不清红在哪；
/// 机器侧读不到断链明细就只能人肉复跑 stderr。空数组表示链条闭合。
///
/// 所有来自契约/执行结果的字符串一律走 `json_escape`——理由里可能带
/// 文件正文、期望值或引号，不转义就会产出半截文档（解析直接失败）。
pub fn to_json_with_chain(
  result : @core.RunResult,
  chain_problems : Array[String],
) -> String {
  let chain_parts = []
  for p in chain_problems {
    chain_parts.push("\"" + json_escape(p) + "\"")
  }
  let parts = []
  for v in result.verdicts {
    let status = match v.status {
      @core.VerdictStatus::Pass => "pass"
      @core.VerdictStatus::Fail => "fail"
      @core.VerdictStatus::Skip => "skip"
      @core.VerdictStatus::Waived => "waived"
    }
    let severity = match v.severity {
      @core.Severity::Blocker => "blocker"
      @core.Severity::Major => "major"
      @core.Severity::Minor => "minor"
    }
    parts.push(
      "{\"id\":\"" +
      json_escape(v.id) +
      "\",\"status\":\"" +
      status +
      "\",\"severity\":\"" +
      severity +
      "\",\"reason\":\"" +
      json_escape(v.reason) +
      "\",\"evidence_id\":\"" +
      json_escape(v.evidence_id) +
      "\",\"waived_at\":\"" +
      json_escape(v.waived_at) +
      "\"}",
    )
  }
  let s = result.summary
  "{" +
  "\"contract\":\"" +
  json_escape(result.contract_name) +
  "\",\"verdicts\":[" +
  join(parts, ",") +
  "],\"chain_problems\":[" +
  join(chain_parts, ",") +
  "],\"summary\":{\"passed\":" +
  s.passed.to_string() +
  ",\"failed\":" +
  s.failed.to_string() +
  ",\"skipped\":" +
  s.skipped.to_string() +
  ",\"waived\":" +
  s.waived.to_string() +
  ",\"has_blocker\":" +
  (if s.has_blocker { "true" } else { "false" }) +
  "},\"coverage\":{\"total\":" +
  result.coverage.total.to_string() +
  ",\"judged\":" +
  result.coverage.judged.to_string() +
  ",\"waived\":" +
  result.coverage.waived.to_string() +
  ",\"kind_counts\":{" +
  join(kind_count_pairs(result.coverage.kind_counts), ",") +
  "}}"
}

///|
/// coverage.kind_counts 数组 → `"command":2,"file":1` 键值对串（只渲染非零项，
/// 零计数不进 JSON——减少噪音；全零时渲染空对象 `{}`）。
fn kind_count_pairs(kind_counts : Array[Int32]) -> Array[String] {
  let pairs = []
  let mut i : Int32 = 0
  while i < kind_counts.length() {
    let name = kind_name_at(i)
    if kind_counts[i] > 0 && name != "" {
      pairs.push("\"" + name + "\":" + kind_counts[i].to_string())
    }
    i = i + 1
  }
  pairs
}

///|
/// 渲染为 Markdown 文本（人读）。
pub fn to_markdown(result : @core.RunResult) -> String {
  let mut out = "# 验收判定报告：\n"
  out = out + result.contract_name + "\n\n"
  out = out + "| 验收项 | 结论 | 级别 | 理由 | 证据 |\n"
  out = out + "| --- | --- | --- | --- | --- |\n"
  for v in result.verdicts {
    let status = match v.status {
      @core.VerdictStatus::Pass => "pass"
      @core.VerdictStatus::Fail => "fail"
      @core.VerdictStatus::Skip => "skip"
      @core.VerdictStatus::Waived => "waived"
    }
    let severity = match v.severity {
      @core.Severity::Blocker => "blocker"
      @core.Severity::Major => "major"
      @core.Severity::Minor => "minor"
    }
    out = out +
      "| " +
      md_cell_escape(v.id) +
      " | " +
      status +
      " | " +
      severity +
      " | " +
      md_cell_escape(v.reason) +
      " | " +
      (if v.evidence_id == "" { "-" } else { md_cell_escape(v.evidence_id) }) +
      " |\n"
  }
  let s = result.summary
  out = out +
    "\n汇总：pass=" +
    s.passed.to_string() +
    " fail=" +
    s.failed.to_string() +
    " skip=" +
    s.skipped.to_string() +
    " waived=" +
    s.waived.to_string() +
    "\n\n## 覆盖率\n\n" +
    "| 指标 | 数值 |\n" +
    "| --- | --- |\n" +
    "| 判定数 | " +
    result.coverage.judged.to_string() +
    " |\n" +
    "| 总数 | " +
    result.coverage.total.to_string() +
    " |\n" +
    "| 豁免数 | " +
    result.coverage.waived.to_string() +
    " |\n"
  out
}

///|
/// 渲染为 JUnit XML（CI 测试收集器消费）。
pub fn to_junit_xml(result : @core.RunResult) -> String {
  let s = result.summary
  let mut out = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
  out = out +
    "<testsuites name=\"" +
    xml_escape(result.contract_name) +
    "\" tests=\"" +
    result.coverage.total.to_string() +
    "\" failures=\"" +
    s.failed.to_string() +
    "\" skipped=\"" +
    (s.skipped + s.waived).to_string() +
    "\">\n"
  out = out +
    "  <testsuite name=\"" +
    xml_escape(result.contract_name) +
    "\" tests=\"" +
    result.coverage.total.to_string() +
    "\" failures=\"" +
    s.failed.to_string() +
    "\" skipped=\"" +
    (s.skipped + s.waived).to_string() +
    "\">\n"
  for v in result.verdicts {
    out = out +
      "    <testcase name=\"" +
      xml_escape(v.id) +
      "\" classname=\"" +
      xml_escape(result.contract_name) +
      "\""
    match v.status {
      @core.VerdictStatus::Pass => out = out + " />\n"
      @core.VerdictStatus::Fail =>
        out = out +
          ">\n      <failure message=\"" +
          xml_escape(v.reason) +
          "\" />\n    </testcase>\n"
      @core.VerdictStatus::Skip =>
        out = out + ">\n      <skipped />\n    </testcase>\n"
      @core.VerdictStatus::Waived =>
        out = out + ">\n      <skipped message=\"waived\" />\n    </testcase>\n"
    }
  }
  out = out + "  </testsuite>\n</testsuites>\n"
  out
}

///|
/// 用分隔符连接字符串数组。
fn join(items : Array[String], sep : String) -> String {
  let mut out = ""
  let mut first = true
  for it in items {
    if first {
      first = false
    } else {
      out = out + sep
    }
    out = out + it
  }
  out
}

///|
/// Markdown 表格单元格转义。
///
/// 理由里可能带命令输出（换行、竖线）：`|` 会把一行表格切成多列，换行会
/// 把整行表格拦腰截断——Markdown 报告就不再是逐行可解析的表格。
/// `|` → `\|`；换行/回车 → `<br>`（保留可读性且不破坏表格结构）。
///
/// **反斜杠必须先转义**：单元格里原本的 `a\|b` 若只把 `|` 转成 `\|`，得到的是
/// `a\\|b`——CommonMark 把 `\\` 读成字面反斜杠，后面那个 `|` 依然是列分隔符，
/// 该行被切出一列，后面所有列整体右移（证据列变成空）。理由里真会带反斜杠：
/// 文件正文与 Windows 路径（`C:\a|b`）都会走到这里。
fn md_cell_escape(s : String) -> String {
  let mut out = ""
  for ch in s {
    match ch {
      '\\' => out = out + "\\\\"
      '|' => out = out + "\\|"
      '\n' => out = out + "<br>"
      '\r' => ()
      _ => out = out + ch.to_string()
    }
  }
  out
}

///|
/// XML 属性值转义（JUnit 的 name / classname / message 都放在属性里）。
///
/// 理由可能带文件正文里的引号与尖括号——不转义就不是合法 XML，
/// CI 的测试收集器会直接解析失败。
///
/// **除 \t / \n / \r 之外的 < 0x20 控制字符一律丢弃**：XML 1.0 连字符引用都不允许
/// 出现它们（`&#27;` 同样非法），任何「转义」写法都救不回来。而理由里真会带控制字符
/// ——`json-path` 的实际值来自被验收的 JSON 文件，文件里一个 ANSI ESC(0x1B) 就让
/// 整份 JUnit 变成不可解析文档（实测：`XmlDocument` 报「0x1B 是无效的字符」）。
fn xml_escape(s : String) -> String {
  let mut out = ""
  for ch in s {
    match ch {
      '&' => out = out + "&amp;"
      '<' => out = out + "&lt;"
      '>' => out = out + "&gt;"
      '"' => out = out + "&quot;"
      '\n' => out = out + "&#10;"
      '\r' => out = out + "&#13;"
      '\t' => out = out + "&#9;"
      _ => if ch.to_int() < 0x20 { () } else { out = out + ch.to_string() }
    }
  }
  out
}

///|
/// 单个十六进制位（0..15 → "0".."f"）。
fn hex_digit(n : Int32) -> String {
  if n < 10 {
    n.to_string()
  } else {
    match n {
      10 => "a"
      11 => "b"
      12 => "c"
      13 => "d"
      14 => "e"
      _ => "f"
    }
  }
}

///|
/// 把 < 0x20 的控制字符编码成 JSON 的 `\u00XX` 转义。
fn unicode_escape(code : Int32) -> String {
  "\\u00" + hex_digit(code / 16 % 16) + hex_digit(code % 16)
}

///|
/// JSON 字符串转义（Omega 语料里含中文理由与引号）。
///
/// 除引号/反斜杠/换行外，还处理退格与换页——它们同样是 < 0x20 的控制字符，
/// 原样写进 JSON 就是非法文档，解析器会在那里报错。
///
/// **其余控制字符一律走 `\u00XX`**：命令 stdout 里可能带 ANSI 转义序列
/// （ESC = 0x1B），也可能带 \u0000..\u001F 的任意字节；JSON 规范要求它们
/// 必须转义，漏一个就是「报告被解析器拒收」，而理由是判据现场的唯一痕迹。
fn json_escape(s : String) -> String {
  let mut out = ""
  for ch in s {
    match ch {
      '"' => out = out + "\\\""
      '\\' => out = out + "\\\\"
      '\n' => out = out + "\\n"
      '\r' => out = out + "\\r"
      '\t' => out = out + "\\t"
      '\u{08}' => out = out + "\\b"
      '\u{0c}' => out = out + "\\f"
      _ =>
        if ch.to_int() < 0x20 {
          out = out + unicode_escape(ch.to_int())
        } else {
          out = out + ch.to_string()
        }
    }
  }
  out
}

///|
/// 判据种类 → DSL 字符串名（与 contract/evidence 包一致）。
fn kind_text(kind : @core.CriterionKind) -> String {
  match kind {
    @core.CriterionKind::Command => "command"
    @core.CriterionKind::File => "file"
    @core.CriterionKind::Http => "http"
    @core.CriterionKind::Metric => "metric"
    @core.CriterionKind::FileContent => "file-content"
    @core.CriterionKind::CommandExists => "command-exists"
    @core.CriterionKind::JsonPath => "json-path"
  }
}

///|
/// coverage.kind_counts 的索引 → DSL 名（顺序同 core.kind_index：
/// Command=0 / File=1 / Http=2 / Metric=3 / FileContent=4 / CommandExists=5 / JsonPath=6）。
fn kind_name_at(i : Int32) -> String {
  match i {
    0 => "command"
    1 => "file"
    2 => "http"
    3 => "metric"
    4 => "file-content"
    5 => "command-exists"
    6 => "json-path"
    _ => ""
  }
}

///|
/// 按 id 在契约里找判据种类；找不到返回空串（不静默编造）。
fn kind_of_criterion(contract : @core.Contract, id : String) -> String {
  for c in contract.criteria {
    if c.id == id {
      return kind_text(c.spec.kind)
    }
  }
  ""
}

///|
/// 渲染为 Omega json 语料形态（见 `docs/competition/omega-integration-mapping.md`）。
///
/// 每条 assertion 都携带 `trace`（契约名 / 验收项 id / 证据 id）——无溯源不出语料；
/// `generated_from` 记录契约文件来源。本函数只渲染，不写文件（落盘由 CLI 以追加方式做，
/// 保证「只写不删」）。
pub fn to_omega_json(
  result : @core.RunResult,
  contract : @core.Contract,
  generated_from : String,
) -> String {
  let assertions = []
  for v in result.verdicts {
    let status = match v.status {
      @core.VerdictStatus::Pass => "pass"
      @core.VerdictStatus::Fail => "fail"
      @core.VerdictStatus::Skip => "skip"
      @core.VerdictStatus::Waived => "waived"
    }
    let severity = match v.severity {
      @core.Severity::Blocker => "blocker"
      @core.Severity::Major => "major"
      @core.Severity::Minor => "minor"
    }
    assertions.push(
      "{\"criterion_id\":\"" +
      json_escape(v.id) +
      "\",\"kind\":\"" +
      kind_of_criterion(contract, v.id) +
      "\",\"severity\":\"" +
      severity +
      "\",\"status\":\"" +
      status +
      "\",\"reason\":\"" +
      json_escape(v.reason) +
      "\",\"evidence_id\":\"" +
      json_escape(v.evidence_id) +
      "\",\"trace\":{\"contract\":\"" +
      json_escape(result.contract_name) +
      "\",\"criterion_id\":\"" +
      json_escape(v.id) +
      "\",\"evidence_id\":\"" +
      json_escape(v.evidence_id) +
      "\"}}",
    )
  }
  let s = result.summary
  "{\"schema\":\"omega-corpus/v0.1\",\"source\":\"moon-acceptance\",\"contract\":\"" +
  json_escape(result.contract_name) +
  "\",\"generated_from\":\"" +
  json_escape(generated_from) +
  "\",\"traceable\":true,\"assertions\":[" +
  join(assertions, ",") +
  "],\"summary\":{\"passed\":" +
  s.passed.to_string() +
  ",\"failed\":" +
  s.failed.to_string() +
  ",\"skipped\":" +
  s.skipped.to_string() +
  ",\"waived\":" +
  s.waived.to_string() +
  ",\"has_blocker\":" +
  (if s.has_blocker { "true" } else { "false" }) +
  "},\"coverage\":{\"total\":" +
  result.coverage.total.to_string() +
  ",\"judged\":" +
  result.coverage.judged.to_string() +
  ",\"waived\":" +
  result.coverage.waived.to_string() +
  "}}"
}

///|
/// 报告层占位入口：把一份判定结果渲染成三种格式。
///
/// 三种格式来自**同一份**判定结果——本函数不做任何判定，只做渲染。
/// CLI 与示例都经它取报告，保证「三种格式条目数一致」这条判据天然成立。
pub fn render_all(result : @core.RunResult) -> (String, String, String) {
  (to_json(result), to_markdown(result), to_junit_xml(result))
}
