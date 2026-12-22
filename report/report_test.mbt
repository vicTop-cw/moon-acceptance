///|
/// Omega 语料渲染的单元测试：溯源字段必须逐条带出，schema/来源不可缺。
/// 渲染层不做判定，只锁「形状」——判定结论的正确性由 core 的测试负责。

///|
test "omega_json_carries_trace_and_schema" {
  let contract = @core.Contract::{
    name: "demo",
    criteria: [
      @core.Criterion::{
        id: "has-readme",
        desc: "README",
        severity: @core.Severity::Blocker,
        spec: @core.empty_spec(@core.CriterionKind::File),
        owner: "",
        expires: "",
        waiver_reason: "",
        skip: false,
      },
    ],
  }
  let result = @core.RunResult::{
    contract_name: "demo",
    verdicts: [
      @core.Verdict::{
        id: "has-readme",
        severity: @core.Severity::Blocker,
        status: @core.VerdictStatus::Pass,
        reason: "判据满足且有证据",
        evidence_id: "has-readme@exists",
        waived_at: "",
      },
    ],
    summary: @core.Summary::{
      passed: 1,
      failed: 0,
      skipped: 0,
      waived: 0,
      has_blocker: false,
    },
    coverage: @core.Coverage::{
      total: 1,
      judged: 1,
      waived: 0,
      kind_counts: [0, 1, 0, 0, 0, 0, 0],
    },
  }
  let text = @report.to_omega_json(result, contract, "examples/demo.yaml")
  assert_true(text.contains("\"schema\":\"omega-corpus/v0.1\""))
  assert_true(text.contains("\"source\":\"moon-acceptance\""))
  assert_true(text.contains("\"generated_from\":\"examples/demo.yaml\""))
  assert_true(text.contains("\"traceable\":true"))
  assert_true(text.contains("\"kind\":\"file\""))
  assert_true(text.contains("\"evidence_id\":\"has-readme@exists\""))
  assert_true(text.contains("\"criterion_id\":\"has-readme\""))
}

///|
/// 豁免项必须带理由进语料（禁止隐式跳过）。
test "omega_json_keeps_waiver_reason" {
  let contract = @core.Contract::{
    name: "demo",
    criteria: [
      @core.Criterion::{
        id: "later",
        desc: "later",
        severity: @core.Severity::Major,
        spec: @core.empty_spec(@core.CriterionKind::Metric),
        owner: "alice",
        expires: "2027-02-01",
        waiver_reason: "native 待支持",
        skip: false,
      },
    ],
  }
  let result = @core.RunResult::{
    contract_name: "demo",
    verdicts: [
      @core.Verdict::{
        id: "later",
        severity: @core.Severity::Major,
        status: @core.VerdictStatus::Waived,
        reason: "native 待支持",
        evidence_id: "",
        waived_at: "2027-01-01",
      },
    ],
    summary: @core.Summary::{
      passed: 0,
      failed: 0,
      skipped: 0,
      waived: 1,
      has_blocker: false,
    },
    coverage: @core.Coverage::{
      total: 1,
      judged: 1,
      waived: 1,
      kind_counts: [0, 0, 0, 1, 0, 0, 0],
    },
  }
  let text = @report.to_omega_json(result, contract, "demo.yaml")
  assert_true(text.contains("\"status\":\"waived\""))
  assert_true(text.contains("native 待支持"))
}

///|
/// 造一份 2 条（1 pass + 1 waived）的判定结果。
fn coverage_result() -> @core.RunResult {
  @core.RunResult::{
    contract_name: "demo",
    verdicts: [
      @core.Verdict::{
        id: "c1",
        severity: @core.Severity::Blocker,
        status: @core.VerdictStatus::Pass,
        reason: "判据满足且有证据",
        evidence_id: "c1@exit=0",
        waived_at: "",
      },
      @core.Verdict::{
        id: "c2",
        severity: @core.Severity::Major,
        status: @core.VerdictStatus::Waived,
        reason: "待支持",
        evidence_id: "",
        waived_at: "2027-01-01",
      },
    ],
    summary: @core.Summary::{
      passed: 1,
      failed: 0,
      skipped: 0,
      waived: 1,
      has_blocker: false,
    },
    coverage: @core.Coverage::{
      total: 2,
      judged: 2,
      waived: 1,
      kind_counts: [0, 0, 0, 0, 0, 0, 0],
    },
  }
}

///|
/// JSON 报告的 coverage 必须同时给出 total / judged / waived。
test "json_coverage_includes_waived" {
  let text = @report.to_json(coverage_result())
  // coverage 含 total/judged/waived 三键；kind_counts 只渲染非零项（全零时空对象）
  assert_true(
    text.contains(
      "\"coverage\":{\"total\":2,\"judged\":2,\"waived\":1,\"kind_counts\":{}",
    ),
  )
}

///|
/// Markdown 报告末尾的覆盖率明细必须是三行表格（判定数 / 总数 / 豁免数），
/// 且**只出现一次**——CLI 因此不再重复追加同名小节。
test "markdown_coverage_detail" {
  let text = @report.to_markdown(coverage_result())
  assert_true(text.contains("## 覆盖率"))
  assert_true(text.contains("| 判定数 | 2 |"))
  assert_true(text.contains("| 总数 | 2 |"))
  assert_true(text.contains("| 豁免数 | 1 |"))
  assert_eq(text.split("## 覆盖率").collect().length(), 2)
}

///|
/// JSON 报告必须转义来自契约/执行结果的字符串。
///
/// 理由里可能带文件正文、期望值或引号（如 `期望 "ok"`），不转义就产出半截文档：
/// `json.loads` 当场失败，CI 读不到任何判定结论。
test "json_escapes_verdict_fields" {
  let result = @core.RunResult::{
    contract_name: "demo\"x",
    verdicts: [
      @core.Verdict::{
        id: "c1",
        severity: @core.Severity::Blocker,
        status: @core.VerdictStatus::Fail,
        reason: "值不匹配：期望 \"ok\"，实际 a\\b\n下一行",
        evidence_id: "c1@x",
        waived_at: "",
      },
    ],
    summary: @core.Summary::{
      passed: 0,
      failed: 1,
      skipped: 0,
      waived: 0,
      has_blocker: true,
    },
    coverage: @core.Coverage::{
      total: 1,
      judged: 1,
      waived: 0,
      kind_counts: [0, 0, 0, 0, 0, 0, 0],
    },
  }
  let text = @report.to_json(result)
  assert_true(text.contains("\"contract\":\"demo\\\"x\""))
  assert_true(text.contains("期望 \\\"ok\\\"，实际 a\\\\b\\n下一行"))
}

///|
/// 证据链断链明细必须进 JSON 报告字段（R16）：
/// 无断链是空数组，有断链逐条带出且转义。
test "json_chain_problems_field" {
  let clean = @report.to_json(coverage_result())
  assert_true(clean.contains("\"chain_problems\":[]"))
  let broken = @report.to_json_with_chain(coverage_result(), [
    "证据 c1 指向不存在的验收项：ghost",
  ])
  assert_true(
    broken.contains(
      "\"chain_problems\":[\"证据 c1 指向不存在的验收项：ghost\"]",
    ),
  )
}

///|
/// JUnit 的 name / classname / message 是 XML 属性，必须转义——
/// 理由里带引号或尖括号时，不转义就不是合法 XML。
test "junit_escapes_attributes" {
  let result = @core.RunResult::{
    contract_name: "demo & co",
    verdicts: [
      @core.Verdict::{
        id: "c<1>",
        severity: @core.Severity::Blocker,
        status: @core.VerdictStatus::Fail,
        reason: "期望 \"ok\" < 实际",
        evidence_id: "",
        waived_at: "",
      },
    ],
    summary: @core.Summary::{
      passed: 0,
      failed: 1,
      skipped: 0,
      waived: 0,
      has_blocker: true,
    },
    coverage: @core.Coverage::{
      total: 1,
      judged: 1,
      waived: 0,
      kind_counts: [0, 0, 0, 0, 0, 0, 0],
    },
  }
  let xml = @report.to_junit_xml(result)
  assert_true(xml.contains("name=\"demo &amp; co\""))
  assert_true(xml.contains("name=\"c&lt;1&gt;\""))
  assert_true(xml.contains("message=\"期望 &quot;ok&quot; &lt; 实际\""))
}

///|
/// Markdown 表格单元格必须转义：理由里的 `|` 会被解析成列分隔符、
/// 换行会把表格行拦腰截断——报告就不再是逐行可解析的表格。
test "markdown_escapes_table_cells" {
  let result = @core.RunResult::{
    contract_name: "demo",
    verdicts: [
      @core.Verdict::{
        id: "c1",
        severity: @core.Severity::Blocker,
        status: @core.VerdictStatus::Fail,
        reason: "stdout 含 a|b\n第二行",
        evidence_id: "c1|exit=1",
        waived_at: "",
      },
    ],
    summary: @core.Summary::{
      passed: 0,
      failed: 1,
      skipped: 0,
      waived: 0,
      has_blocker: true,
    },
    coverage: @core.Coverage::{
      total: 1,
      judged: 1,
      waived: 0,
      kind_counts: [0, 0, 0, 0, 0, 0, 0],
    },
  }
  let md = @report.to_markdown(result)
  assert_true(md.contains("stdout 含 a\\|b<br>第二行"))
  assert_true(md.contains("| c1\\|exit=1 |"))
  // 该验收项只能占**一行**表格：若 `|` / 换行未转义，它会被拆成多行。
  let mut hits = 0
  for line in md.split("\n") {
    if line.contains("c1\\|exit=1") {
      hits = hits + 1
    }
  }
  assert_eq(hits, 1)
}

///|
/// Markdown 单元格的反斜杠必须先于竖线转义（回归锁：BUG-43）。
///
/// 旧实现只把 `|` 写成 `\|`，原先带反斜杠的 `a\|b` 于是变成 `a\\|b`——
/// CommonMark 把 `\\` 读成字面反斜杠，剩下的 `|` 仍是列分隔符：该行多切一列、
/// 后续列整体右移，报告看起来「有一条验收项的结论跑到了证据列」。
test "markdown_escapes_backslash_before_pipe" {
  let result = @core.RunResult::{
    contract_name: "demo",
    verdicts: [
      @core.Verdict::{
        id: "c1",
        severity: @core.Severity::Major,
        status: @core.VerdictStatus::Fail,
        reason: "文件内容不含期望片段：a\\|b",
        evidence_id: "",
        waived_at: "",
      },
    ],
    summary: @core.Summary::{
      passed: 0,
      failed: 1,
      skipped: 0,
      waived: 0,
      has_blocker: false,
    },
    coverage: @core.Coverage::{
      total: 1,
      judged: 1,
      waived: 0,
      kind_counts: [0, 0, 0, 0, 0, 0, 0],
    },
  }
  let md = @report.to_markdown(result)
  // 反斜杠被转成 `\\`，竖线再被转成 `\|` ⇒ 文本形态是 `a\\\|b`。
  assert_true(md.contains("a\\\\\\|b"))
  assert_false(md.contains("a\\\\|b"))
}

///|
/// 三份报告的验收项条数一致（规格 §7 的一致性判据）。
test "three_formats_same_verdict_count" {
  let result = coverage_result()
  let (json, md, xml) = @report.render_all(result)
  assert_true(json.contains("\"c1\""))
  assert_true(json.contains("\"c2\""))
  assert_true(md.contains("| c1 |"))
  assert_true(md.contains("| c2 |"))
  assert_true(xml.contains("name=\"c1\""))
  assert_true(xml.contains("name=\"c2\""))
}

///|
/// **负路径**：理由里的控制字符（命令输出的 ANSI ESC、NUL 等）必须转成
/// `\u00XX`——JSON 规范要求 < 0x20 的字符一律转义，漏一个整份报告
/// 就再也解析不回来，而理由是判据现场的唯一痕迹。
test "json_escapes_control_chars" {
  let result = @core.RunResult::{
    contract_name: "demo",
    verdicts: [
      @core.Verdict::{
        id: "c1",
        severity: @core.Severity::Blocker,
        status: @core.VerdictStatus::Fail,
        reason: "\u{1b}[31m红\u{0}失败",
        evidence_id: "c1@exit=1",
        waived_at: "",
      },
    ],
    summary: @core.Summary::{
      passed: 0,
      failed: 1,
      skipped: 0,
      waived: 0,
      has_blocker: true,
    },
    coverage: @core.Coverage::{
      total: 1,
      judged: 1,
      waived: 0,
      kind_counts: [0, 0, 0, 0, 0, 0, 0],
    },
  }
  let json = @report.to_json(result)
  assert_true(json.contains("\\u001b"))
  assert_true(json.contains("\\u0000"))
  // 原始控制字符不得出现在产物里（否则解析器在那里报错）。
  assert_false(json.contains("\u{1b}"))
  assert_false(json.contains("\u{0}"))
  // 非控制字符必须原样保留（转义别把中文吃了）。
  assert_true(json.contains("红"))
}

///|
/// **负路径**：JUnit 的 XML 属性里不能出现 < 0x20 控制字符——XML 1.0 连
/// `&#27;` 这样的字符引用都不允许。理由里的 ANSI ESC / NUL 必须被丢弃，
/// 否则整份 XML 不可解析（实测 `XmlDocument`：0x1B 是无效的字符）。
test "junit_drops_illegal_control_chars" {
  let result = @core.RunResult::{
    contract_name: "demo",
    verdicts: [
      @core.Verdict::{
        id: "c1",
        severity: @core.Severity::Blocker,
        status: @core.VerdictStatus::Fail,
        reason: "\u{1b}[31mred\u{0}tail",
        evidence_id: "c1@exit=1",
        waived_at: "",
      },
    ],
    summary: @core.Summary::{
      passed: 0,
      failed: 1,
      skipped: 0,
      waived: 0,
      has_blocker: true,
    },
    coverage: @core.Coverage::{
      total: 1,
      judged: 1,
      waived: 0,
      kind_counts: [0, 0, 0, 0, 0, 0, 0],
    },
  }
  let xml = @report.to_junit_xml(result)
  assert_false(xml.contains("\u{1b}"))
  assert_false(xml.contains("\u{0}"))
  // 丢弃控制字符不等于丢弃整条理由：可读部分必须留下来。
  assert_true(xml.contains("message=\"[31mredtail\""))
}

///|
/// JUnit 两层的 `skipped` 计数必须一致：`testsuites` 已经把 skip + waived 计入，
/// 而 `testsuite` 此前干脆没有这个属性——单个 suite 的消费者读到的是「0 跳过」，
/// 与总计数互相矛盾。
test "junit_testsuite_carries_skipped_count" {
  let result = @core.RunResult::{
    contract_name: "demo",
    verdicts: [
      @core.Verdict::{
        id: "c1",
        severity: @core.Severity::Blocker,
        status: @core.VerdictStatus::Pass,
        reason: "判据满足且有证据",
        evidence_id: "c1@exists",
        waived_at: "",
      },
      @core.Verdict::{
        id: "c2",
        severity: @core.Severity::Minor,
        status: @core.VerdictStatus::Skip,
        reason: "契约显式跳过",
        evidence_id: "",
        waived_at: "",
      },
      @core.Verdict::{
        id: "c3",
        severity: @core.Severity::Minor,
        status: @core.VerdictStatus::Waived,
        reason: "已登记豁免",
        evidence_id: "",
        waived_at: "2027-01-01",
      },
    ],
    summary: @core.Summary::{
      passed: 1,
      failed: 0,
      skipped: 1,
      waived: 1,
      has_blocker: false,
    },
    coverage: @core.Coverage::{
      total: 3,
      judged: 3,
      waived: 1,
      kind_counts: [0, 0, 0, 0, 0, 0, 0],
    },
  }
  let xml = @report.to_junit_xml(result)
  let mut suite_skipped = 0
  for line in xml.split("\n") {
    if line.contains("<testsuite ") && line.contains("skipped=\"2\"") {
      suite_skipped = suite_skipped + 1
    }
  }
  assert_eq(suite_skipped, 1)
}

///|
/// P1：omega 语料与 fist-mbt SpecRecord.content 的兼容形态——
/// 整份语料是单行合法 JSON（可作 content 直接入 SpecRecord），
/// 且 assertion 的 trace 三键齐全（契约名/验收项 id/证据 id）。
test "omega_json_is_single_line_json_for_spec_content" {
  let contract = @core.Contract::{
    name: "p1-demo",
    criteria: [
      @core.Criterion::{
        id: "c1",
        desc: "P1 对表项",
        severity: @core.Severity::Blocker,
        spec: @core.empty_spec(@core.CriterionKind::Command),
        owner: "",
        expires: "",
        waiver_reason: "",
        skip: false,
      },
    ],
  }
  let result = @core.RunResult::{
    contract_name: "p1-demo",
    verdicts: [
      @core.Verdict::{
        id: "c1",
        severity: @core.Severity::Blocker,
        status: @core.VerdictStatus::Pass,
        reason: "判据满足且有证据",
        evidence_id: "c1@exit=0",
        waived_at: "",
      },
    ],
    summary: @core.Summary::{
      passed: 1,
      failed: 0,
      skipped: 0,
      waived: 0,
      has_blocker: false,
    },
    coverage: @core.Coverage::{
      total: 1,
      judged: 1,
      waived: 0,
      kind_counts: [1, 0, 0, 0, 0, 0, 0],
    },
  }
  let text = @report.to_omega_json(result, contract, "p1-demo.yaml")
  // 单行：无内嵌换行（SpecRecord.content 单行形态约束）
  assert_true(!text.contains("\n"))
  // trace 三键齐全
  assert_true(text.contains("\"trace\":{\"contract\":\"p1-demo\""))
  assert_true(text.contains("\"criterion_id\":\"c1\""))
  assert_true(text.contains("\"evidence_id\":\"c1@exit=0\""))
}

///|
/// P1：waived assertion 在语料中携带 reason（禁止隐式跳过——
/// 与 fist-mbt omega「只写不删」语义对齐）。
test "omega_json_waived_carries_reason_for_fist_compat" {
  let contract = @core.Contract::{
    name: "p1-waive",
    criteria: [
      @core.Criterion::{
        id: "w1",
        desc: "豁免项",
        severity: @core.Severity::Major,
        spec: @core.empty_spec(@core.CriterionKind::Command),
        owner: "alice",
        expires: "2027-01-01",
        waiver_reason: "native 后端待支持",
        skip: false,
      },
    ],
  }
  let result = @core.RunResult::{
    contract_name: "p1-waive",
    verdicts: [
      @core.Verdict::{
        id: "w1",
        severity: @core.Severity::Major,
        status: @core.VerdictStatus::Waived,
        reason: "native 后端待支持",
        evidence_id: "",
        waived_at: "2027-01-01",
      },
    ],
    summary: @core.Summary::{
      passed: 0,
      failed: 0,
      skipped: 0,
      waived: 1,
      has_blocker: false,
    },
    coverage: @core.Coverage::{
      total: 1,
      judged: 1,
      waived: 1,
      kind_counts: [1, 0, 0, 0, 0, 0, 0],
    },
  }
  let text = @report.to_omega_json(result, contract, "p1-waive.yaml")
  assert_true(text.contains("\"status\":\"waived\""))
  assert_true(text.contains("\"reason\":\"native 后端待支持\""))
  assert_true(text.contains("\"waived\":1"))
}

///|
/// P2 字段渲染：kind_counts 非零项进 JSON coverage（command:2，零计数不渲染）。
test "json_coverage_kind_counts_renders_nonzero" {
  let result = @core.RunResult::{
    contract_name: "kc",
    verdicts: [],
    summary: @core.Summary::{
      passed: 0,
      failed: 0,
      skipped: 0,
      waived: 0,
      has_blocker: false,
    },
    coverage: @core.Coverage::{
      total: 2,
      judged: 2,
      waived: 0,
      kind_counts: [2, 0, 0, 0, 0, 0, 0],
    },
  }
  let text = @report.to_json(result)
  assert_true(text.contains("\"kind_counts\":{\"command\":2}"))
  // 零计数不渲染（file 为 0 不出现）
  assert_true(!text.contains("\"file\":"))
}

///|
/// P2 字段渲染：waived_at 进 JSON verdicts（Waived 项携带，Pass 项空串）。
test "json_verdicts_carry_waived_at" {
  let text = @report.to_json(coverage_result())
  // c2 是 Waived 且 waived_at=2027-01-01
  assert_true(text.contains("\"waived_at\":\"2027-01-01\""))
  // c1 是 Pass 且 waived_at 空串（字段存在但值为空）
  assert_true(text.contains("\"waived_at\":\"\""))
}
