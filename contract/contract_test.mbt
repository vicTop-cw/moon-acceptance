///|
/// 契约解析层测试：正向能解出结构，负向必须带行号报错。
///
/// 负向用例是解析层「fail-closed」纪律的锁：静默降级会让错误契约跑出假绿。

///|
const VALID_YAML : String = "name: demo\n" +
  "criteria:\n" +
  "  - id: has-readme\n" +
  "    desc: README 存在\n" +
  "    kind: file\n" +
  "    severity: blocker\n" +
  "    spec:\n" +
  "      path: README.md\n" +
  "      matches: moon-acceptance\n" +
  "  - id: cov\n" +
  "    desc: 覆盖率不低于 80\n" +
  "    kind: metric\n" +
  "    severity: major\n" +
  "    spec:\n" +
  "      metric: coverage_percent\n" +
  "      compare: gte\n" +
  "      threshold: 80.0\n" +
  "      path: cov.txt\n"

///|
test "parse_valid_contract" {
  match @contract.parse_contract(VALID_YAML) {
    @contract.ParseOutcome::Ok(c) => {
      assert_eq(c.name, "demo")
      assert_eq(c.criteria.length(), 2)
      assert_eq(c.criteria[0].id, "has-readme")
      assert_eq(c.criteria[0].severity, @core.Severity::Blocker)
      assert_eq(c.criteria[1].spec.threshold, 80.0)
    }
    @contract.ParseOutcome::Err(e) => fail("不应解析失败：" + e.message)
  }
}

///|
/// 解析结果必须过 structural validate（id 唯一、desc 非空）。
test "parsed_contract_is_valid" {
  match @contract.parse_contract(VALID_YAML) {
    @contract.ParseOutcome::Ok(c) =>
      assert_eq(@contract.validate(c).length(), 0)
    @contract.ParseOutcome::Err(e) => fail("不应解析失败：" + e.message)
  }
}

///|
/// **负路径**：缺 name 即失败，错误带行号。
test "parse_fail_missing_name" {
  let text = "criteria:\n  - id: a\n    desc: d\n    kind: file\n    severity: minor\n    spec:\n      path: x\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Err(e) => {
      assert_true(e.message.contains("缺少必填字段 name"))
      assert_true(e.line > 0)
    }
    @contract.ParseOutcome::Ok(_) => fail("缺 name 不应解析成功")
  }
}

///|
/// **负路径**：未知 kind 即失败，错误里点名种类。
test "parse_fail_unknown_kind" {
  let text = "name: x\ncriteria:\n  - id: a\n    desc: d\n    kind: script\n    severity: minor\n    spec: {}\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Err(e) =>
      assert_true(e.message.contains("未知判据种类：script"))
    @contract.ParseOutcome::Ok(_) => fail("未知 kind 不应解析成功")
  }
}

///|
/// **负路径**：豁免字段只给其一即失败（避免无期限豁免）。
test "parse_fail_waiver_pair" {
  let text = "name: x\ncriteria:\n  - id: a\n    desc: d\n    kind: file\n    severity: minor\n    owner: alice\n    expires: \"2027-01-01\"\n    spec:\n      path: x\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Err(e) =>
      assert_true(
        e.message.contains("豁免必须同时给出 expires 与 waiver_reason"),
      )
    @contract.ParseOutcome::Ok(_) =>
      fail("豁免字段不成对不应解析成功")
  }
}

///|
/// **负路径**：id 重复即失败，并点名重复的 id。
test "parse_fail_duplicate_id" {
  let text = "name: x\ncriteria:\n  - id: a\n    desc: d\n    kind: file\n    severity: minor\n    spec:\n      path: x\n  - id: a\n    desc: d2\n    kind: file\n    severity: minor\n    spec:\n      path: y\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Err(e) =>
      assert_true(e.message.contains("验收项 id 重复：a"))
    @contract.ParseOutcome::Ok(_) => fail("重复 id 不应解析成功")
  }
}

///|
/// **负路径**：command 判据空 command 即失败。
test "parse_fail_empty_command" {
  let text = "name: x\ncriteria:\n  - id: a\n    desc: d\n    kind: command\n    severity: blocker\n    spec:\n      command: []\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Err(e) =>
      assert_true(e.message.contains("command 判据必须给出 command"))
    @contract.ParseOutcome::Ok(_) => fail("空 command 不应解析成功")
  }
}

///|
/// 新增三类判据都能解析出正确的 spec 字段。
test "parse_new_criterion_kinds" {
  let text = "name: x\n" +
    "criteria:\n" +
    "  - id: fc\n" +
    "    desc: d\n" +
    "    kind: file-content\n" +
    "    severity: major\n" +
    "    spec:\n" +
    "      path: README.md\n" +
    "      contains: moon-acceptance\n" +
    "      not_contains: TODO\n" +
    "  - id: ce\n" +
    "    desc: d\n" +
    "    kind: command-exists\n" +
    "    severity: major\n" +
    "    spec:\n" +
    "      program: moon\n" +
    "  - id: jp\n" +
    "    desc: d\n" +
    "    kind: json-path\n" +
    "    severity: major\n" +
    "    spec:\n" +
    "      path: report.json\n" +
    "      json_path: summary.passed\n" +
    "      expect_value: 3\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Ok(c) => {
      assert_eq(c.criteria.length(), 3)
      assert_eq(c.criteria[0].spec.kind, @core.CriterionKind::FileContent)
      assert_eq(c.criteria[0].spec.contains, "moon-acceptance")
      assert_eq(c.criteria[0].spec.not_contains, "TODO")
      assert_eq(c.criteria[1].spec.program, "moon")
      assert_eq(c.criteria[2].spec.json_path, "summary.passed")
      assert_eq(c.criteria[2].spec.expect_value, "3")
      assert_eq(@contract.validate(c).length(), 0)
    }
    @contract.ParseOutcome::Err(e) =>
      fail("新判据不应解析失败：" + e.message)
  }
}

///|
/// **负路径**：file-content 既无 contains 也无 not_contains 即失败。
test "parse_fail_file_content_without_assertion" {
  let text = "name: x\ncriteria:\n  - id: fc\n    desc: d\n    kind: file-content\n    severity: major\n    spec:\n      path: README.md\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Err(e) =>
      assert_true(
        e.message.contains(
          "file-content 判据必须给出 contains 或 not_contains",
        ),
      )
    @contract.ParseOutcome::Ok(_) =>
      fail("无断言的 file-content 不应解析成功")
  }
}

///|
/// **负路径**：command-exists 缺 program 即失败。
test "parse_fail_command_exists_without_program" {
  let text = "name: x\ncriteria:\n  - id: ce\n    desc: d\n    kind: command-exists\n    severity: major\n    spec: {}\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Err(e) =>
      assert_true(
        e.message.contains("command-exists 判据必须给出 program"),
      )
    @contract.ParseOutcome::Ok(_) =>
      fail("缺 program 的 command-exists 不应解析成功")
  }
}

///|
/// **负路径**：json-path 缺 json_path 即失败。
test "parse_fail_json_path_without_path_expr" {
  let text = "name: x\ncriteria:\n  - id: jp\n    desc: d\n    kind: json-path\n    severity: major\n    spec:\n      path: r.json\n      expect_value: 1\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Err(e) =>
      assert_true(e.message.contains("json-path 判据必须给出 json_path"))
    @contract.ParseOutcome::Ok(_) =>
      fail("缺 json_path 的 json-path 不应解析成功")
  }
}

///|
/// **正向（空契约的对照）**：最小契约（一条验收项）解析成功且 validate 干净。
test "parse_minimal_contract_ok" {
  let text = "name: minimal\ncriteria:\n  - id: only\n    desc: d\n    kind: file\n    severity: blocker\n    spec:\n      path: README.md\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Ok(c) => {
      assert_eq(c.name, "minimal")
      assert_eq(c.criteria.length(), 1)
      assert_eq(@contract.validate(c).length(), 0)
    }
    @contract.ParseOutcome::Err(e) =>
      fail("最小契约不应解析失败：" + e.message)
  }
}

///|
/// **负路径（空契约）**：criteria 为空列表即失败。
test "parse_fail_empty_criteria" {
  let text = "name: x\ncriteria: []\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Err(e) =>
      assert_true(e.message.contains("criteria 不得为空"))
    @contract.ParseOutcome::Ok(_) => fail("空 criteria 不应解析成功")
  }
}

///|
/// **负路径（空契约）**：缺 criteria 即失败。
test "parse_fail_missing_criteria" {
  let text = "name: x\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Err(e) =>
      assert_true(e.message.contains("缺少必填字段 criteria"))
    @contract.ParseOutcome::Ok(_) => fail("缺 criteria 不应解析成功")
  }
}

///|
/// **负路径（空契约）**：名字为空即失败（空名契约无法溯源）。
test "parse_fail_empty_name" {
  let text = "name: \"\"\ncriteria:\n  - id: a\n    desc: d\n    kind: file\n    severity: minor\n    spec:\n      path: x\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Err(e) =>
      assert_true(e.message.contains("契约名 name 不得为空"))
    @contract.ParseOutcome::Ok(_) => fail("空 name 不应解析成功")
  }
}

///|
/// **负路径（非法判据类型）**：kind 不是标量（列表）即失败。
test "parse_fail_kind_not_scalar" {
  let text = "name: x\ncriteria:\n  - id: a\n    desc: d\n    kind: [command]\n    severity: minor\n    spec: {}\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Err(e) =>
      assert_true(e.message.contains("kind 必须是字符串"))
    @contract.ParseOutcome::Ok(_) =>
      fail("列表形态 kind 不应解析成功")
  }
}

///|
/// **负路径（非法判据类型）**：spec 不是映射即失败。
test "parse_fail_spec_not_map" {
  let text = "name: x\ncriteria:\n  - id: a\n    desc: d\n    kind: file\n    severity: minor\n    spec: README.md\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Err(e) =>
      assert_true(e.message.contains("的 spec 必须是映射"))
    @contract.ParseOutcome::Ok(_) => fail("非映射 spec 不应解析成功")
  }
}

///|
/// **负路径（判据参数类型）**：metric 的 threshold 非数值即失败。
test "parse_fail_metric_threshold_type" {
  let text = "name: x\ncriteria:\n  - id: m\n    desc: d\n    kind: metric\n    severity: major\n    spec:\n      metric: cov\n      threshold: high\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Err(e) =>
      assert_true(e.message.contains("threshold 必须是数值"))
    @contract.ParseOutcome::Ok(_) =>
      fail("非数值 threshold 不应解析成功")
  }
}

///|
/// **正向（重复项对照）**：id 互不相同时允许任意多个验收项。
test "parse_distinct_ids_ok" {
  let text = "name: x\ncriteria:\n  - id: a\n    desc: d\n    kind: file\n    severity: minor\n    spec:\n      path: a\n  - id: b\n    desc: d\n    kind: file\n    severity: minor\n    spec:\n      path: b\n  - id: c\n    desc: d\n    kind: file\n    severity: minor\n    spec:\n      path: c\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Ok(c) => assert_eq(c.criteria.length(), 3)
    @contract.ParseOutcome::Err(e) =>
      fail("不同 id 不应解析失败：" + e.message)
  }
}

///|
/// **负路径（顶层形状）**：顶层不是映射即失败。
test "parse_fail_top_level_not_map" {
  let text = "- name: x\n- criteria: []\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Err(e) =>
      assert_true(e.message.contains("顶层必须是映射"))
    @contract.ParseOutcome::Ok(_) => fail("顶层非映射不应解析成功")
  }
}

///|
/// **正向**：手工构造的合法契约过 validate 零问题。
test "validate_clean_contract" {
  let contract = @core.Contract::{
    name: "demo",
    criteria: [
      @core.Criterion::{
        id: "a",
        desc: "d",
        severity: @core.Severity::Minor,
        spec: @core.empty_spec(@core.CriterionKind::File),
        owner: "",
        expires: "",
        waiver_reason: "",
        skip: false,
      },
    ],
  }
  // empty_spec 的 file 判据 path 为空，应被点名；赋予 path 后应清零。
  assert_eq(@contract.validate(contract).length(), 1)
  let spec = @core.empty_spec(@core.CriterionKind::File)
  let fixed = @core.Contract::{
    name: "demo",
    criteria: [
      @core.Criterion::{
        id: "a",
        desc: "d",
        severity: @core.Severity::Minor,
        spec: { ..spec, path: "README.md", },
        owner: "",
        expires: "",
        waiver_reason: "",
        skip: false,
      },
    ],
  }
  assert_eq(@contract.validate(fixed).length(), 0)
}

///|
/// **负路径**：validate 一次报清多处违规（空名 / 空列表 / 重复 id / 缺 desc）。
test "validate_reports_all_problems" {
  let spec = @core.empty_spec(@core.CriterionKind::Command)
  let contract = @core.Contract::{
    name: "",
    criteria: [
      @core.Criterion::{
        id: "dup",
        desc: "",
        severity: @core.Severity::Blocker,
        spec,
        owner: "",
        expires: "",
        waiver_reason: "",
        skip: false,
      },
      @core.Criterion::{
        id: "dup",
        desc: "d",
        severity: @core.Severity::Blocker,
        spec,
        owner: "",
        expires: "",
        waiver_reason: "",
        skip: false,
      },
    ],
  }
  let problems = @contract.validate(contract)
  assert_true(problems.any(fn(p) { p.contains("契约名不得为空") }))
  assert_true(problems.any(fn(p) { p.contains("缺少 desc") }))
  assert_true(problems.any(fn(p) { p.contains("验收项 id 重复：dup") }))
  assert_true(
    problems.any(fn(p) { p.contains("是 command 判据但未给出 command") }),
  )
  // 两条 command 判据 + 空名 + 缺 desc + 重复 id
  assert_eq(problems.length(), 5)
}

///|
/// **负路径**：validate 对空契约（零验收项）也报问题。
test "validate_empty_contract" {
  let contract = @core.Contract::{ name: "x", criteria: [], }
  let problems = @contract.validate(contract)
  assert_eq(problems.length(), 1)
  assert_true(problems[0].contains("至少需要一条验收项"))
}

///|
/// **负路径**：豁免字段必须成对——解析层拦了，validate 也要拦，
/// 否则手工构造的 Contract 能绕过解析层造出「只有到期日没有理由」的豁免。
test "validate_rejects_half_waiver" {
  let spec = @core.empty_spec(@core.CriterionKind::File)
  let half = @core.Contract::{
    name: "demo",
    criteria: [
      @core.Criterion::{
        id: "a",
        desc: "d",
        severity: @core.Severity::Minor,
        spec: { ..spec, path: "README.md", },
        owner: "o",
        expires: "2027-01-31",
        waiver_reason: "",
        skip: false,
      },
    ],
  }
  let problems = @contract.validate(half)
  assert_eq(problems.length(), 1)
  assert_true(
    problems[0].contains("豁免必须同时给出 expires 与 waiver_reason"),
  )
}

///|
/// **正向**：豁免字段成对给出时 validate 零问题（与解析层同口径）。
test "validate_accepts_paired_waiver" {
  let spec = @core.empty_spec(@core.CriterionKind::File)
  let paired = @core.Contract::{
    name: "demo",
    criteria: [
      @core.Criterion::{
        id: "a",
        desc: "d",
        severity: @core.Severity::Minor,
        spec: { ..spec, path: "README.md", },
        owner: "o",
        expires: "2027-01-31",
        waiver_reason: "外部依赖未就绪",
        skip: false,
      },
    ],
  }
  assert_eq(@contract.validate(paired).length(), 0)
}

///|
/// **负路径**：豁免项没有 owner 即失败——无主豁免到期没人销账，
/// 规格 §3.1 把 owner 列为豁免项必填，解析层不能默默放行。
test "parse_fail_waiver_without_owner" {
  let text = "name: x\ncriteria:\n  - id: a\n    desc: d\n    kind: file\n    severity: minor\n    expires: \"2027-01-01\"\n    waiver_reason: \"等外部依赖\"\n    spec:\n      path: x\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Err(e) =>
      assert_true(e.message.contains("豁免项必须给出 owner"))
    @contract.ParseOutcome::Ok(_) =>
      fail("无 owner 的豁免不应解析成功")
  }
}

///|
/// **负路径**：手工构造的豁免项没有 owner，validate 同样必须拦。
test "validate_rejects_waiver_without_owner" {
  let spec = @core.empty_spec(@core.CriterionKind::File)
  let contract = @core.Contract::{
    name: "demo",
    criteria: [
      @core.Criterion::{
        id: "a",
        desc: "d",
        severity: @core.Severity::Minor,
        spec: { ..spec, path: "README.md", },
        owner: "",
        expires: "2027-01-31",
        waiver_reason: "外部依赖未就绪",
        skip: false,
      },
    ],
  }
  let problems = @contract.validate(contract)
  assert_true(problems.any(fn(p) { p.contains("豁免必须有 owner") }))
}

///|
/// **负路径**：metric 缺 `path` 即解析失败——指标值从哪读必须在契约里写明，
/// 否则运行期只能报「source-empty」，契约看着合法却注定拿不到值。
test "parse_fail_metric_without_path" {
  let text = "name: x\ncriteria:\n  - id: m\n    desc: d\n    kind: metric\n    severity: major\n    spec:\n      metric: cov\n      threshold: 80.0\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Err(e) =>
      assert_true(e.message.contains("metric 判据必须给出 path"))
    @contract.ParseOutcome::Ok(_) =>
      fail("缺 path 的 metric 不应解析成功")
  }
}

///|
/// **负路径**：手工构造的 metric 缺 path，validate 同样必须拦。
test "validate_rejects_metric_without_path" {
  let spec = @core.empty_spec(@core.CriterionKind::Metric)
  let contract = @core.Contract::{
    name: "demo",
    criteria: [
      @core.Criterion::{
        id: "m",
        desc: "d",
        severity: @core.Severity::Major,
        spec: { ..spec, metric: "cov", threshold: 80.0, },
        owner: "",
        expires: "",
        waiver_reason: "",
        skip: false,
      },
    ],
  }
  let problems = @contract.validate(contract)
  assert_true(
    problems.any(fn(p) { p.contains("是 metric 判据但未给出 path") }),
  )
}

///|
/// **负路径**：spec 里的未知字段必须报错——sha256x 拼错会被静默读成空串，
/// 「哈希必须匹配」悄悄降级成「文件存在即过」，报告仍说通过。
test "parse_fail_unknown_spec_field" {
  let text = "name: x\ncriteria:\n  - id: a\n    desc: d\n    kind: file\n    severity: minor\n    spec:\n      path: x\n      sha256x: abc\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Err(e) =>
      assert_true(e.message.contains("spec 有未知字段：sha256x"))
    @contract.ParseOutcome::Ok(_) => fail("spec 未知字段不应解析成功")
  }
}

///|
/// **负路径**：验收项条目的未知字段同样报错——expire 拼错会让豁免
/// 静默失效（到期日读成空串），判定在没有任何提示的情况下变红。
test "parse_fail_unknown_criterion_field" {
  let text = "name: x\ncriteria:\n  - id: a\n    desc: d\n    kind: file\n    severity: minor\n    expire: \"2027-01-01\"\n    spec:\n      path: x\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Err(e) =>
      assert_true(e.message.contains("验收项未知字段：expire"))
    @contract.ParseOutcome::Ok(_) =>
      fail("验收项未知字段不应解析成功")
  }
}

///|
/// **负路径**：顶层未知字段报错（ersion 这类字段解析层不消费，
/// 留着只会让作者以为它生效了）。
test "parse_fail_unknown_top_level_field" {
  let text = "name: x\nversion: 2\ncriteria:\n  - id: a\n    desc: d\n    kind: file\n    severity: minor\n    spec:\n      path: x\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Err(e) =>
      assert_true(e.message.contains("顶层未知字段：version"))
    @contract.ParseOutcome::Ok(_) =>
      fail("顶层未知字段不应解析成功")
  }
}

///|
/// **输入兼容**：UTF-8 BOM 必须被剥掉再解析。
///
/// Windows 记事本 / PowerShell 5.1 的 `-Encoding utf8` 默认写 BOM；不剥就会把
/// 第一个键读成 `\uFEFFname`，报「顶层未知字段：﻿name」——指向一个看起来正确
/// 的字段，维护者猜不到是编码问题。
test "parse_accepts_utf8_bom" {
  let text = "\u{FEFF}" + VALID_YAML
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Ok(c) => {
      assert_eq(c.name, "demo")
      assert_eq(c.criteria.length(), 2)
    }
    @contract.ParseOutcome::Err(e) =>
      fail("带 BOM 的契约不应解析失败：" + e.message)
  }
}

///|
/// **负路径**：可选字段给了非标量必须报错，不能静默读成空串。
///
/// `sha256: [abc]` 在旧实现里被 `opt_string` 读成 `""`，于是「哈希必须匹配」
/// 降级成「文件存在即过」，报告仍然 pass——与字段拼错同一类假 GREEN。
test "parse_fail_non_scalar_sha256" {
  let text = "name: x\ncriteria:\n  - id: a\n    desc: d\n    kind: file\n    severity: minor\n    spec:\n      path: x\n      sha256:\n        - abc\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Err(e) => {
      assert_true(e.message.contains("验收项 a 的 sha256 必须是标量"))
      assert_true(e.message.contains("第 "))
    }
    @contract.ParseOutcome::Ok(_) => fail("非标量 sha256 不应解析成功")
  }
}

///|
/// **负路径**：`matches` 给成映射同样必须报错（内容断言不得降级为「文件存在即过」）。
test "parse_fail_non_scalar_matches" {
  let text = "name: x\ncriteria:\n  - id: a\n    desc: d\n    kind: file\n    severity: minor\n    spec:\n      path: x\n      matches:\n        pattern: abc\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Err(e) =>
      assert_true(e.message.contains("验收项 a 的 matches 必须是标量"))
    @contract.ParseOutcome::Ok(_) =>
      fail("非标量 matches 不应解析成功")
  }
}

///|
/// **负路径**：豁免字段的非标量同样 fail-closed——`expires` 给成列表时
/// 旧实现读成空串，豁免静默失效，到期日形同不存在。
test "parse_fail_non_scalar_owner" {
  let text = "name: x\ncriteria:\n  - id: a\n    desc: d\n    kind: file\n    severity: minor\n    owner:\n      team: platform\n    spec:\n      path: x\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Err(e) =>
      assert_true(e.message.contains("验收项 a 的 owner 必须是标量"))
    @contract.ParseOutcome::Ok(_) => fail("非标量 owner 不应解析成功")
  }
}

///|
/// **负路径**：`compare` 给成映射必须报错。
///
/// 旧实现在 `scalar_text` 返回 None 时落回 `CompareOp::Gte`——`compare: {gte: true}`
/// 被静默当成「没写 compare」，判定按 `>=` 跑。用户写了一个解析不了的比较方向，
/// 拿到的却是另一个方向上的 pass/fail，报告里没有任何痕迹（与 sha256 同类假 GREEN）。
test "parse_fail_non_scalar_compare" {
  let text = "name: x\ncriteria:\n  - id: a\n    desc: d\n    kind: metric\n    severity: minor\n    spec:\n      metric: m\n      compare:\n        gte: true\n      threshold: 1\n      path: x\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Err(e) => {
      assert_true(e.message.contains("验收项 a 的 compare 必须是标量"))
      assert_true(e.message.contains("第 "))
    }
    @contract.ParseOutcome::Ok(_) =>
      fail("非标量 compare 不应解析成功")
  }
}

///|
/// **正向**：`compare` 缺省仍是 `gte`（规格 §4.4「compare 可缺省」）。
test "parse_metric_defaults_compare_gte" {
  let text = "name: x\ncriteria:\n  - id: a\n    desc: d\n    kind: metric\n    severity: minor\n    spec:\n      metric: m\n      threshold: 1\n      path: x\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Ok(c) =>
      assert_eq(c.criteria[0].spec.compare, @core.CompareOp::Gte)
    @contract.ParseOutcome::Err(e) =>
      fail("缺省 compare 应解析成功：" + e.message)
  }
}

///|
/// **正向**：`skip: true` + `owner` 解析成功，并真的落到 `Criterion.skip`。
///
/// 此前 `skip` 不在已知字段表里，写进契约直接报「验收项未知字段：skip」——
/// 规格 §6 早已把 `skip` 列为一档判定状态，而 DSL 里根本写不出来。
test "parse_skip_true_sets_flag" {
  let text = "name: x\ncriteria:\n  - id: a\n    desc: d\n    kind: file\n    severity: major\n    owner: alice\n    skip: true\n    spec:\n      path: README.md\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Ok(c) => assert_eq(c.criteria[0].skip, true)
    @contract.ParseOutcome::Err(e) =>
      fail("带 owner 的 skip 应解析成功：" + e.message)
  }
}

///|
/// **缺省不是 true**：不写 `skip` 或显式写 `false` 都是「不跳过」。
test "parse_skip_false_is_default" {
  let implicit = "name: x\ncriteria:\n  - id: a\n    desc: d\n    kind: file\n    severity: minor\n    spec:\n      path: x\n"
  let explicit = "name: x\ncriteria:\n  - id: a\n    desc: d\n    kind: file\n    severity: minor\n    skip: false\n    spec:\n      path: x\n"
  match @contract.parse_contract(implicit) {
    @contract.ParseOutcome::Ok(c) => assert_eq(c.criteria[0].skip, false)
    @contract.ParseOutcome::Err(e) =>
      fail("缺省 skip 应解析成功：" + e.message)
  }
  match @contract.parse_contract(explicit) {
    @contract.ParseOutcome::Ok(c) => assert_eq(c.criteria[0].skip, false)
    @contract.ParseOutcome::Err(e) =>
      fail("skip: false 应解析成功：" + e.message)
  }
}

///|
/// **负路径**：`skip` 只认布尔。`skip: "yes"` 在读取侧与「没写」难分，
/// 静默当 false 会让作者以为跳过了、判据照跑。
test "parse_skip_non_bool_rejected" {
  let text = "name: x\ncriteria:\n  - id: a\n    desc: d\n    kind: file\n    severity: minor\n    owner: alice\n    skip: \"yes\"\n    spec:\n      path: x\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Err(e) => {
      assert_true(e.message.contains("验收项 a 的 skip 必须是布尔值"))
      assert_true(e.message.contains("第 "))
    }
    @contract.ParseOutcome::Ok(_) => fail("字符串 skip 不应解析成功")
  }
}

///|
/// **负路径**：阻断项不允许 `skip`——门禁最后一层不能被「自报不适用」绕过。
test "parse_skip_rejects_blocker" {
  let text = "name: x\ncriteria:\n  - id: a\n    desc: d\n    kind: file\n    severity: blocker\n    owner: alice\n    skip: true\n    spec:\n      path: x\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Err(e) =>
      assert_true(e.message.contains("blocker 验收项不允许 skip"))
    @contract.ParseOutcome::Ok(_) => fail("blocker 的 skip 不应解析成功")
  }
}

///|
/// **负路径**：`skip` 与豁免互斥——一条验收项只能有一个状态来源，
/// 不靠分支顺序决定它算 skip 还是 waived。
test "parse_skip_conflicts_with_waiver" {
  let text = "name: x\ncriteria:\n  - id: a\n    desc: d\n    kind: file\n    severity: minor\n    owner: alice\n    skip: true\n    expires: \"2027-01-01\"\n    waiver_reason: \"等外部依赖\"\n    spec:\n      path: x\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Err(e) =>
      assert_true(e.message.contains("skip 与豁免不能同时给出"))
    @contract.ParseOutcome::Ok(_) => fail("skip + 豁免不应解析成功")
  }
}

///|
/// **负路径**：`skip: true` 必须署名——无主跳过是无人负责的隐形豁免。
test "parse_skip_requires_owner" {
  let text = "name: x\ncriteria:\n  - id: a\n    desc: d\n    kind: file\n    severity: minor\n    skip: true\n    spec:\n      path: x\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Err(e) =>
      assert_true(e.message.contains("skip 必须给出 owner"))
    @contract.ParseOutcome::Ok(_) =>
      fail("无 owner 的 skip 不应解析成功")
  }
}

///|
/// **负路径**：手工构造的 Contract 绕过解析层时，`validate` 必须同口径拦下
/// 三条 skip 不变量（blocker / 无 owner / 与豁免混用），一次报清。
test "validate_rejects_skip_violations" {
  let spec = @core.empty_spec(@core.CriterionKind::File)
  let contract = @core.Contract::{
    name: "demo",
    criteria: [
      @core.Criterion::{
        id: "b",
        desc: "d",
        severity: @core.Severity::Blocker,
        spec: { ..spec, path: "x", },
        owner: "",
        expires: "2027-01-01",
        waiver_reason: "等外部依赖",
        skip: true,
      },
    ],
  }
  let problems = @contract.validate(contract)
  assert_true(
    problems.any(fn(p) { p.contains("是 blocker 判据但被标了 skip") }),
  )
  assert_true(
    problems.any(fn(p) { p.contains("skip 与豁免不能同时给出") }),
  )
  assert_true(problems.any(fn(p) { p.contains("skip 必须有 owner") }))
}

///|
/// **负路径**：`desc:` 留空必须在**解析期**就带行号失败。
///
/// 旧行为：`scalar_text(Null)` 把空值读成 `""`，解析层放行；第二道门
/// `validate` 才报「缺少 desc」——那条错误没有行号，与规格 §5 相反。
test "parse_fail_empty_desc_has_line" {
  let text = "name: x\ncriteria:\n  - id: a\n    desc:\n    kind: file\n    severity: minor\n    spec:\n      path: x\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Err(e) => {
      assert_true(e.message.contains("验收项 a 的 desc 不得为空"))
      // 行号口径与同文件其它「验收项级」错误一致：指向该验收项的 `id` 行。
      assert_true(e.line == 3)
    }
    @contract.ParseOutcome::Ok(_) => fail("空 desc 不应解析成功")
  }
}

///|
/// **负路径**：`kind:` 留空必须点名验收项并带行号，而不是报
/// 「未知判据种类：」——冒号后什么都没有，维护者无从判断是漏填还是拼错。
test "parse_fail_empty_kind_names_item" {
  let text = "name: x\ncriteria:\n  - id: a\n    desc: d\n    kind:\n    severity: minor\n    spec:\n      path: x\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Err(e) => {
      assert_true(e.message.contains("验收项 a 的 kind 不得为空"))
      assert_true(e.line == 3)
    }
    @contract.ParseOutcome::Ok(_) => fail("空 kind 不应解析成功")
  }
}

///|
/// **负路径**：`severity:` 留空同口径（与 `未知严重级别：` 分开）。
test "parse_fail_empty_severity_names_item" {
  let text = "name: x\ncriteria:\n  - id: a\n    desc: d\n    kind: file\n    severity:\n    spec:\n      path: x\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Err(e) => {
      assert_true(e.message.contains("验收项 a 的 severity 不得为空"))
      assert_true(e.line == 3)
    }
    @contract.ParseOutcome::Ok(_) => fail("空 severity 不应解析成功")
  }
}

///|
/// **负路径**：`id:` 留空也要带行号（此前 `line_of("id: ")` 在值本就为空时
/// 必然落空，错误退化成无行号）。
test "parse_fail_empty_id_has_line" {
  let text = "name: x\ncriteria:\n  - id:\n    desc: d\n    kind: file\n    severity: minor\n    spec:\n      path: x\n"
  match @contract.parse_contract(text) {
    @contract.ParseOutcome::Err(e) => {
      assert_true(e.message.contains("验收项 id 不得为空"))
      assert_true(e.line == 3)
    }
    @contract.ParseOutcome::Ok(_) => fail("空 id 不应解析成功")
  }
}

///|
/// DSL 别名归一化：parse_kind 常用别名（cmd/exists/http-status 等）解析到同枚举。
test "parse_kind_aliases_normalize" {
  match @contract.parse_kind("cmd") {
    Ok(k) => assert_eq(k, @core.CriterionKind::Command)
    Err(m) => abort("cmd: " + m)
  }
  match @contract.parse_kind("exists") {
    Ok(k) => assert_eq(k, @core.CriterionKind::CommandExists)
    Err(m) => abort("exists: " + m)
  }
  match @contract.parse_kind("http-status") {
    Ok(k) => assert_eq(k, @core.CriterionKind::Http)
    Err(m) => abort("http-status: " + m)
  }
  match @contract.parse_kind("jsonpath") {
    Ok(k) => assert_eq(k, @core.CriterionKind::JsonPath)
    Err(m) => abort("jsonpath: " + m)
  }
  // 主名仍解析（回归）
  match @contract.parse_kind("command") {
    Ok(k) => assert_eq(k, @core.CriterionKind::Command)
    Err(m) => abort("command: " + m)
  }
  // 未知名仍报错（不静默降级）
  match @contract.parse_kind("bogus") {
    Ok(_) => fail("bogus 不应解析成功")
    Err(_) => ()
  }
}

///|
/// DSL 别名归一化：parse_severity 常用别名（critical/warn/nit 等）解析到同枚举。
test "parse_severity_aliases_normalize" {
  match @contract.parse_severity("critical") {
    Ok(s) => assert_eq(s, @core.Severity::Blocker)
    Err(m) => abort("critical: " + m)
  }
  match @contract.parse_severity("warn") {
    Ok(s) => assert_eq(s, @core.Severity::Major)
    Err(m) => abort("warn: " + m)
  }
  match @contract.parse_severity("nit") {
    Ok(s) => assert_eq(s, @core.Severity::Minor)
    Err(m) => abort("nit: " + m)
  }
  // 主名仍解析（回归）
  match @contract.parse_severity("blocker") {
    Ok(s) => assert_eq(s, @core.Severity::Blocker)
    Err(m) => abort("blocker: " + m)
  }
  match @contract.parse_severity("bogus") {
    Ok(_) => fail("bogus 不应解析成功")
    Err(_) => ()
  }
}

///|
/// DSL 别名归一化：parse_compare 常用别名（ge/<=/equal 等）解析到同枚举。
test "parse_compare_aliases_normalize" {
  match @contract.parse_compare("ge") {
    Ok(o) => assert_eq(o, @core.CompareOp::Gte)
    Err(m) => abort("ge: " + m)
  }
  match @contract.parse_compare("<=") {
    Ok(o) => assert_eq(o, @core.CompareOp::Lte)
    Err(m) => abort("<=: " + m)
  }
  match @contract.parse_compare("equal") {
    Ok(o) => assert_eq(o, @core.CompareOp::Eq)
    Err(m) => abort("equal: " + m)
  }
  // 主名仍解析（回归）
  match @contract.parse_compare("gte") {
    Ok(o) => assert_eq(o, @core.CompareOp::Gte)
    Err(m) => abort("gte: " + m)
  }
  match @contract.parse_compare("bogus") {
    Ok(_) => fail("bogus 不应解析成功")
    Err(_) => ()
  }
}
