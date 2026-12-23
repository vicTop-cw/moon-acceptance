///|
/// CLI 展示层测试：参数解析 fail-closed、覆盖率明细形状固定、解释文本带证据。
/// 退出码语义由 dispatch 负责（需真实 IO），此处只锁纯函数部分。

///|
/// 造一份判定结果（2 条：一条通过、一条豁免）。
fn sample_result() -> @core.RunResult {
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
/// 正向：check 带契约路径。
test "parse_args_check" {
  match parse_args(["check", "contract.yaml"]) {
    Ok(Command::Check(path)) => assert_eq(path, "contract.yaml")
    Ok(_) => fail("应解析为 Check")
    Err(msg) => fail("不应失败：" + msg)
  }
}

///|
/// **旗标位置无关**：旗标写在契约路径之前也必须解析出同一个路径。
///
/// 此前按 `args[1]` 取路径，`check --format markdown c.yaml` 会把
/// `--format` 当成契约文件，报「契约文件不存在：--format」。
test "parse_args_flag_before_positional" {
  match parse_args(["check", "--format", "markdown", "contract.yaml"]) {
    Ok(Command::Check(path)) => assert_eq(path, "contract.yaml")
    Ok(_) => fail("应解析为 Check")
    Err(msg) => fail("不应失败：" + msg)
  }
  match parse_args(["explain", "--format", "json", "contract.yaml", "c1"]) {
    Ok(Command::Explain(path, id)) => {
      assert_eq(path, "contract.yaml")
      assert_eq(id, "c1")
    }
    Ok(_) => fail("应解析为 Explain")
    Err(msg) => fail("不应失败：" + msg)
  }
  // `--emit-omega` 的可选取值不算位置参数：路径写在旗标前也要认出来。
  match
    parse_args(["check", "--emit-omega", "temp/corpus.jsonl", "contract.yaml"]) {
    Ok(Command::Check(path)) => assert_eq(path, "contract.yaml")
    Ok(_) => fail("应解析为 Check")
    Err(msg) => fail("不应失败：" + msg)
  }
}

///|
/// 位置参数抽取：只留非旗标 token，顺序保持原样。
test "positionals_keeps_order_and_skips_flags" {
  let got = positionals(["check", "--format", "markdown", "contract.yaml"])
  assert_eq(got.length(), 2)
  assert_eq(got[0], "check")
  assert_eq(got[1], "contract.yaml")
  assert_eq(positionals(["check", "a.yaml", "--emit-omega"]).length(), 2)
  assert_eq(positionals(["check"]).length(), 1)
}

///|
/// **负路径**：check 缺路径即报错（不静默跑空契约）。
test "parse_args_check_requires_path" {
  match parse_args(["check"]) {
    Ok(_) => fail("缺路径不应解析成功")
    Err(msg) => assert_true(msg.contains("check 需要契约文件路径"))
  }
}

///|
/// **负路径**：未知子命令即报错并点名。
test "parse_args_unknown_subcommand" {
  match parse_args(["run", "x"]) {
    Ok(_) => fail("未知子命令不应解析成功")
    Err(msg) => assert_true(msg.contains("未知子命令：run"))
  }
}

///|
/// **负路径**：explain 缺验收项 id 即报错。
test "parse_args_explain_requires_id" {
  match parse_args(["explain", "c.yaml"]) {
    Ok(_) => fail("缺 id 不应解析成功")
    Err(msg) =>
      assert_true(
        msg.contains("explain 需要契约文件路径与验收项 id"),
      )
  }
}

///|
/// 覆盖率明细：Markdown 表格必须含判定数 / 总数 / 豁免数三行。
test "coverage_report_markdown_shape" {
  let text = format_coverage_report(sample_result())
  assert_true(text.contains("## 覆盖率"))
  assert_true(text.contains("| 指标 | 数值 |"))
  assert_true(text.contains("| 判定数 | 2 |"))
  assert_true(text.contains("| 总数 | 2 |"))
  assert_true(text.contains("| 豁免数 | 1 |"))
}

///|
/// 覆盖率单行文本同样带出豁免数（与明细同口径）。
test "format_coverage_includes_waived" {
  let text = format_coverage(sample_result())
  assert_true(text.contains("判定 2 / 总数 2"))
  assert_true(text.contains("豁免 1"))
}

///|
/// 解释文本：通过项带证据 id，豁免项证据显示为 `-`。
test "format_explain_with_and_without_evidence" {
  let result = sample_result()
  match format_explain(result, "c1") {
    Ok(text) => {
      assert_true(text.contains("结论=pass"))
      assert_true(text.contains("证据=c1@exit=0"))
    }
    Err(msg) => fail("c1 应可解释：" + msg)
  }
  match format_explain(result, "c2") {
    Ok(text) => assert_true(text.contains("证据=-"))
    Err(msg) => fail("c2 应可解释：" + msg)
  }
}

///|
/// **负路径**：解释不存在的验收项即报错（不静默输出空）。
test "format_explain_unknown_id" {
  match format_explain(sample_result(), "nope") {
    Ok(_) => fail("不存在的 id 不应解释成功")
    Err(msg) => assert_true(msg.contains("契约中没有验收项：nope"))
  }
}

///|
/// 正向：--format 三种取值（含别名）都接受；缺省为 json。
test "parse_format_accepts_known" {
  match parse_format(["check", "c.yaml", "--format", "markdown"]) {
    Ok(f) => assert_eq(f, "markdown")
    Err(msg) => fail("markdown 应被接受：" + msg)
  }
  match parse_format(["check", "c.yaml", "--format", "junit"]) {
    Ok(f) => assert_eq(f, "junit")
    Err(msg) => fail("junit 应被接受：" + msg)
  }
  match parse_format(["check", "c.yaml"]) {
    Ok(f) => assert_eq(f, "json")
    Err(msg) => fail("缺省格式不应失败：" + msg)
  }
}

///|
/// **负路径**：未知 --format 取值即报错，不静默回落 JSON。
test "parse_format_rejects_unknown" {
  match parse_format(["check", "c.yaml", "--format", "yaml"]) {
    Ok(f) => fail("未知格式不应被接受：" + f)
    Err(msg) => assert_true(msg.contains("未知报告格式：yaml"))
  }
}

///|
/// **负路径**：--format 缺值即报错。
test "parse_format_requires_value" {
  match parse_format(["check", "c.yaml", "--format"]) {
    Ok(f) => fail("缺值不应解析成功：" + f)
    Err(msg) => assert_true(msg.contains("--format 缺少取值"))
  }
}

///|
/// **负路径**：拼错的旗标被点名，不被静默忽略；
/// 同一旗标重复出现同样报错（只有一个生效，另一个会被静默丢弃）。
test "validate_flags_rejects_unknown" {
  match validate_flags(["check", "c.yaml", "--formt", "json"]) {
    Ok(_) => fail("未知旗标不应通过")
    Err(msg) => assert_true(msg.contains("未知旗标：--formt"))
  }
  match validate_flags(["check", "c.yaml", "--format", "json"]) {
    Ok(_) => ()
    Err(msg) => fail("已知旗标不应失败：" + msg)
  }
}

///|
/// **负路径**：重复旗标报错并点名，避免「看到的格式与参数表不一致」。
test "validate_flags_rejects_duplicate" {
  match
    validate_flags([
      "check", "c.yaml", "--format", "json", "--format", "markdown",
    ]) {
    Ok(_) => fail("重复 --format 不应通过")
    Err(msg) => assert_true(msg.contains("重复旗标：--format"))
  }
  match
    validate_flags([
      "check", "c.yaml", "--emit-omega", "a.jsonl", "--emit-omega",
    ]) {
    Ok(_) => fail("重复 --emit-omega 不应通过")
    Err(msg) => assert_true(msg.contains("重复旗标：--emit-omega"))
  }
}

///|
/// 证据链报告：空问题返回空串；有断链逐条点名且带条数。
test "format_chain_report_shape" {
  assert_eq(format_chain_report([]), "")
  let text = format_chain_report([
    "证据 e1 缺少契约名（溯源链断在第 1 环）", "验收项 c1 有执行结果但缺证据记录",
  ])
  assert_true(text.contains("证据链断链 2 处"))
  assert_true(text.contains("  - 证据 e1 缺少契约名"))
  assert_true(
    text.contains("  - 验收项 c1 有执行结果但缺证据记录"),
  )
}

///|
/// **负路径**：给子命令用不上的旗标同样被点名（explain 不接受 --format）。
test "validate_flags_for_rejects_flag_foreign_to_subcommand" {
  match validate_flags_for(Command::Check("c.yaml"), ["--format", "json"]) {
    Ok(_) => ()
    Err(msg) => fail("check 应接受 --format：" + msg)
  }
  match validate_flags_for(Command::Check("c.yaml"), ["--emit-omega"]) {
    Ok(_) => ()
    Err(msg) => fail("check 应接受 --emit-omega：" + msg)
  }
  match
    validate_flags_for(Command::Explain("c.yaml", "c1"), ["--format", "json"]) {
    Ok(_) => fail("explain 不应接受 --format")
    Err(msg) =>
      assert_true(msg.contains("该子命令不接受旗标：--format"))
  }
  match validate_flags_for(Command::Coverage("c.yaml"), ["--emit-omega"]) {
    Ok(_) => fail("coverage 不应接受 --emit-omega")
    Err(msg) =>
      assert_true(msg.contains("该子命令不接受旗标：--emit-omega"))
  }
}

///|
/// **负路径**：全局未知旗标优先按「未知旗标」报错，不混成「子命令不接受」。
test "validate_flags_for_keeps_unknown_flag_message" {
  match validate_flags_for(Command::Explain("c.yaml", "c1"), ["--nope"]) {
    Ok(_) => fail("未知旗标不应通过")
    Err(msg) => assert_true(msg.contains("未知旗标：--nope"))
  }
}

///|
/// 机器可读格式判定：`json` / `junit` / `xml` 的 stdout 不能被人类文本污染。
test "is_machine_format_splits_report_from_diagnostics" {
  assert_true(is_machine_format("json"))
  assert_true(is_machine_format("junit"))
  assert_true(is_machine_format("xml"))
  assert_true(!is_machine_format("markdown"))
  assert_true(!is_machine_format("md"))
}

///|
/// 运行前错误的分流与「报告正文独占 stdout」同口径：
/// 机器可读格式下错误走 stderr，人读格式留在 stdout。
test "error_goes_to_stderr_follows_machine_format" {
  assert_true(error_goes_to_stderr("json"))
  assert_true(error_goes_to_stderr("junit"))
  assert_true(error_goes_to_stderr("xml"))
  assert_false(error_goes_to_stderr("markdown"))
  assert_false(error_goes_to_stderr("md"))
}

///|
/// 位置参数计数：成对旗标的取值不算位置参数，`--emit-omega` 的可选取值也不算。
test "count_positionals_skips_flag_values" {
  assert_eq(count_positionals(["check", "c.yaml"]), 1)
  assert_eq(count_positionals(["check", "c.yaml", "--format", "markdown"]), 1)
  assert_eq(count_positionals(["check", "c.yaml", "--emit-omega"]), 1)
  assert_eq(
    count_positionals(["check", "c.yaml", "--emit-omega", "out.jsonl"]),
    1,
  )
  assert_eq(
    count_positionals([
      "check", "c.yaml", "--emit-omega", "out.jsonl", "--format", "json",
    ]),
    1,
  )
  assert_eq(count_positionals(["check", "c.yaml", "extra.yaml"]), 2)
  assert_eq(count_positionals(["explain", "c.yaml", "c1"]), 2)
}

///|
/// **负路径**：多写一个文件路径即报错，不做静默忽略（只跑第一份最危险）。
test "validate_positionals_rejects_extra" {
  match
    validate_positionals(Command::Check("c.yaml"), [
      "check", "c.yaml", "extra.yaml",
    ]) {
    Ok(_) => fail("多余位置参数不应通过")
    Err(msg) => assert_true(msg.contains("多余的位置参数"))
  }
  match
    validate_positionals(Command::Explain("c.yaml", "c1"), [
      "explain", "c.yaml", "c1", "extra",
    ]) {
    Ok(_) => fail("多余位置参数不应通过")
    Err(msg) => assert_true(msg.contains("多余的位置参数"))
  }
}

///|
/// **正向**：合法位置参数（含旗标取值）通过校验。
test "validate_positionals_accepts_well_formed" {
  match
    validate_positionals(Command::Coverage("c.yaml"), ["coverage", "c.yaml"]) {
    Ok(_) => ()
    Err(msg) => fail("coverage 单路径应通过：" + msg)
  }
  match
    validate_positionals(Command::Check("c.yaml"), [
      "check", "c.yaml", "--format", "junit",
    ]) {
    Ok(_) => ()
    Err(msg) => fail("check 带格式旗标应通过：" + msg)
  }
  match
    validate_positionals(Command::Check("c.yaml"), [
      "check", "c.yaml", "--emit-omega", "temp/corpus.jsonl",
    ]) {
    Ok(_) => ()
    Err(msg) => fail("--emit-omega 带输出路径应通过：" + msg)
  }
}

///|
/// Omega 语料能否走 stdout：只有人读格式可以，机器可读格式必须显式给路径。
///
/// 否则 `check --format json --emit-omega`（默认格式即 json）会把语料追加到
/// 报告正文之后，重定向得到的就是两截文档。
test "omega_stdout_only_for_human_format" {
  assert_true(omega_may_use_stdout("markdown"))
  assert_true(omega_may_use_stdout("md"))
  assert_false(omega_may_use_stdout("json"))
  assert_false(omega_may_use_stdout("junit"))
  assert_false(omega_may_use_stdout("xml"))
}

///|
/// `--emit-omega` 目的地校验：机器格式缺路径即拒绝，人读格式放行。
test "validate_omega_stdout_fails_closed" {
  match validate_omega_stdout("json", true, false) {
    Ok(_) => fail("json + 无路径应被拒")
    Err(msg) => assert_true(msg.contains("必须给出输出路径"))
  }
  match validate_omega_stdout("json", true, true) {
    Ok(_) => ()
    Err(msg) => fail("json + 有路径应通过：" + msg)
  }
  match validate_omega_stdout("markdown", true, false) {
    Ok(_) => ()
    Err(msg) => fail("markdown 允许输出到 stdout：" + msg)
  }
  match validate_omega_stdout("json", false, false) {
    Ok(_) => ()
    Err(msg) => fail("未给 --emit-omega 时不应校验目的地：" + msg)
  }
}

///|
/// 运行时前缀剥离：js 是 `node <cli.js> <用户参数>`，native 是 `<exe> <用户参数>`。
///
/// 只剥这两段——若按「第一个已知子命令」截断，子命令之前的旗标会被静默丢弃，
/// 未知子命令也会退化成「缺少子命令」。
test "user_args_strips_runtime_prefix" {
  let js = user_args(["C:/node/node.exe", "C:/build/cli.js", "check", "c.yaml"])
  assert_eq(js.length(), 2)
  assert_eq(js[0], "check")
  assert_eq(js[1], "c.yaml")
  let native = user_args(["C:/build/cli.exe", "check", "c.yaml"])
  assert_eq(native.length(), 2)
  assert_eq(native[0], "check")
  assert_eq(user_args([]).length(), 0)
  // 用户参数里恰好以 .js 结尾的路径不得被当成脚本前缀剥掉（只在第二个 token 判）。
  let contract_js = user_args(["cli.exe", "check", "spec.js"])
  assert_eq(contract_js.length(), 2)
  assert_eq(contract_js[1], "spec.js")
}

///|
/// **旗标在子命令之前**：剥离运行时前缀后必须原样保留，交给 positionals 解析。
///
/// 此前 main 从第一个已知子命令开始取参数，`--format markdown check c.yaml`
/// 的旗标在截断时被丢弃，输出仍是默认 json——用户看到的格式与参数表不一致。
test "user_args_keeps_flag_before_subcommand" {
  let args = user_args([
    "node.exe", "cli.js", "--format", "markdown", "check", "c.yaml",
  ])
  assert_eq(args.length(), 4)
  assert_eq(args[0], "--format")
  match parse_args(args) {
    Ok(Command::Check(path)) => assert_eq(path, "c.yaml")
    Ok(_) => fail("应解析为 Check")
    Err(msg) => fail("不应失败：" + msg)
  }
  // 拼错子命令也要走到「未知子命令」，而不是「缺少子命令」。
  match parse_args(user_args(["node.exe", "cli.js", "chek", "c.yaml"])) {
    Ok(_) => fail("未知子命令不应解析成功")
    Err(msg) => assert_true(msg.contains("未知子命令：chek"))
  }
}

///|
/// **参数解析失败也要按格式分流**：`check --format json`（缺路径）时
/// 错误行不能打到 stdout——否则 stdout 非空且不可解析，CI 无法用
/// 「stdout 非空」区分「报告产出了」与「参数错了」。
///
/// 未给 `--format` 时默认格式是 json（机器可读），同样走 stderr；
/// 只有人读格式（markdown）与格式本身非法（未知值）才留在 stdout。
test "machine_for_args_routes_parse_errors" {
  assert_true(machine_for_args(["check", "--format", "json"]))
  assert_true(machine_for_args(["check", "--format", "junit"]))
  assert_true(machine_for_args(["check", "--format", "xml"]))
  // 缺省格式 = json ⇒ 机器可读。
  assert_true(machine_for_args(["check"]))
  assert_false(machine_for_args(["check", "--format", "markdown"]))
  assert_false(machine_for_args(["check", "--format", "md"]))
  // 未知格式：格式没解析出来，按人读处理（与 dispatch 同口径）。
  assert_false(machine_for_args(["check", "--format", "yaml"]))
}

///|
/// `collect_skips` 只收 `skip: true` 的验收项——判定内核据此把结论写成 `skip`。
///
/// 这条锁的是接线：解析层能解出 `skip`，若 CLI 不把它传给 `judge`，
/// 跳过项会退化成「无执行结果 ⇒ fail」，契约写法与报告结论对不上。
test "collect_skips_only_flagged" {
  let spec = @core.empty_spec(@core.CriterionKind::File)
  let contract = @core.Contract::{
    name: "demo",
    criteria: [
      @core.Criterion::{
        id: "run",
        desc: "d",
        severity: @core.Severity::Major,
        spec: { ..spec, path: "README.md", },
        owner: "",
        expires: "",
        waiver_reason: "",
        skip: false,
      },
      @core.Criterion::{
        id: "skipped",
        desc: "d",
        severity: @core.Severity::Major,
        spec: { ..spec, path: "README.md", },
        owner: "alice",
        expires: "",
        waiver_reason: "",
        skip: true,
      },
    ],
  }
  let skips = collect_skips(contract)
  assert_true(skips.contains("skipped"))
  assert_false(skips.contains("run"))
  assert_eq(skips.length(), 1)
}

///|
/// 帮助入口：`--help` / `-h` 解析为 `Help`（而不是「缺少子命令」的错误）。
///
/// 此前 `--help` 走的是「未知旗标 / 缺少子命令」那条路，退出码 3——
/// 想查用法的人拿到的是一条错误。
test "parse_args_help_flags" {
  match parse_args(["--help"]) {
    Ok(Command::Help) => ()
    Ok(_) => fail("--help 应解析为 Help")
    Err(msg) => fail("--help 不应失败：" + msg)
  }
  match parse_args(["-h"]) {
    Ok(Command::Help) => ()
    Ok(_) => fail("-h 应解析为 Help")
    Err(msg) => fail("-h 不应失败：" + msg)
  }
  // 帮助优先于其余参数校验：参数不合法也要能出用法。
  match parse_args(["check", "--formt", "json", "--help"]) {
    Ok(Command::Help) => ()
    Ok(_) => fail("带 --help 应解析为 Help")
    Err(msg) => fail("帮助优先，不应失败：" + msg)
  }
}

///|
/// 裸词 `help` 只在**首位置参数**（子命令槽位）时才成立。
///
/// 否则 `check help`（契约文件恰好叫 help）会被悄悄改成打印用法——
/// 用户以为跑了契约，实际什么都没跑。
test "parse_args_help_word_only_in_subcommand_slot" {
  match parse_args(["help"]) {
    Ok(Command::Help) => ()
    Ok(_) => fail("裸词 help 应解析为 Help")
    Err(msg) => fail("help 不应失败：" + msg)
  }
  match parse_args(["check", "help"]) {
    Ok(Command::Check(path)) => assert_eq(path, "help")
    Ok(_) => fail("check help 应解析为 Check")
    Err(msg) => fail("check help 不应失败：" + msg)
  }
}

///|
/// 用法文本必须点名三个子命令与五个退出码——退出码是契约的一部分，
/// 不该只藏在规格文件里。
test "help_text_lists_commands_and_exit_codes" {
  let text = help_text()
  assert_true(text.contains("check <contract>"))
  assert_true(text.contains("explain <contract> <id>"))
  assert_true(text.contains("coverage <contract>"))
  assert_true(text.contains("0 通过"))
  assert_true(text.contains("4 证据链断裂"))
}

///|
/// `append_line` 必须保证「追加的是一整行」（回归锁：BUG-42）。
///
/// 回归现场：既有语料末行没有换行时，旧实现写成 `{"prev":1}{"schema":…}`——
/// 两个 JSON 对象黏在同一行，整份 JSONL 从此两行都读不回来。语料可能由别的
/// 工具或人手写过，末尾有没有换行不是本工具能假定的。
test "append_line_keeps_one_record_per_line" {
  let path = "temp/r16_append_probe.jsonl"
  if !@fs.path_exists("temp") {
    @fs.create_dir("temp") catch {
      _ => fail("测试夹具目录创建失败")
    }
  }
  @fs.write_string_to_file(path, "{\"prev\":1}") catch {
    _ => fail("测试夹具写入失败")
  }
  let first = append_line(path, "{\"next\":2}")
  let text_no_newline = @fs.read_file_to_string(path) catch {
    _ => fail("读取失败")
  }
  assert_true(first is Ok(_))
  assert_eq(text_no_newline, "{\"prev\":1}\n{\"next\":2}\n")
  // 末行本来就有换行时不得多出空行。
  let second = append_line(path, "{\"next\":3}")
  let text_with_newline = @fs.read_file_to_string(path) catch {
    _ => fail("读取失败")
  }
  assert_true(second is Ok(_))
  assert_eq(text_with_newline, "{\"prev\":1}\n{\"next\":2}\n{\"next\":3}\n")
  @fs.remove_file(path) catch {
    _ => ()
  }
}

///|
/// P2 字段渲染：format_explain 对 Waived 项携带「豁免至=」（waived_at 人读面）。
test "format_explain_waived_carries_waived_at" {
  match format_explain(sample_result(), "c2") {
    Ok(text) => {
      assert_true(text.contains("结论=waived"))
      assert_true(text.contains("豁免至=2027-01-01"))
    }
    Err(m) => abort("explain c2: " + m)
  }
}

///|
/// P2 字段渲染：format_explain 对 Pass 项**不**携带豁免至（waived_at 空串不渲染）。
test "format_explain_pass_omits_waived_at" {
  match format_explain(sample_result(), "c1") {
    Ok(text) => {
      assert_true(text.contains("结论=pass"))
      assert_true(!text.contains("豁免至"))
    }
    Err(m) => abort("explain c1: " + m)
  }
}

///|
/// P2 字段渲染：format_coverage 对非零 kind_counts 追加「判据种类」摘要；
/// 全零（sample_result）不追加（避免噪音）。
test "format_coverage_kind_counts_summary" {
  // sample_result 的 kind_counts 全零 ⇒ 不追加判据种类
  let zero = format_coverage(sample_result())
  assert_true(!zero.contains("判据种类"))
  // 构造非零 kind_counts（command×2 file×1）⇒ 追加摘要
  let nz = @core.RunResult::{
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
      total: 3,
      judged: 3,
      waived: 0,
      kind_counts: [2, 1, 0, 0, 0, 0, 0],
    },
  }
  let text = format_coverage(nz)
  assert_true(text.contains("判据种类"))
  assert_true(text.contains("command×2"))
  assert_true(text.contains("file×1"))
  // 零计数不出现（http 为 0）
  assert_true(!text.contains("http×"))
}

///|
/// P5-6 集成锁：render_chosen 三格式同源——同一 result 经 check 主流程的
/// 格式分派（render_chosen）产出三格式，verdict 条目数一致（c1/c2 都在）。
/// 这是 CLI check 主流程的格式分派点直接锁（report 层 render_all 的 CLI 侧等价）。
test "render_chosen_three_formats_same_verdicts" {
  let result = sample_result()
  // JSON（默认）：c1/c2 + chain_problems 空
  let json = render_chosen(result, "json", [])
  assert_true(json.contains("\"c1\""))
  assert_true(json.contains("\"c2\""))
  assert_true(json.contains("\"chain_problems\":[]"))
  // Markdown（md 别名）：表格行 c1/c2
  let md = render_chosen(result, "md", [])
  assert_true(md.contains("| c1 |"))
  assert_true(md.contains("| c2 |"))
  // JUnit（xml 别名）：testcase name c1/c2
  let xml = render_chosen(result, "xml", [])
  assert_true(xml.contains("name=\"c1\""))
  assert_true(xml.contains("name=\"c2\""))
}

///|
/// P5-6 集成锁：render_chosen 的 chain_problems 只进 JSON（机器侧断链明细）——
/// markdown/junit 不带 chain_problems（人读/CI 格式纯净，断链走 stderr 人读报告）。
test "render_chosen_chain_problems_json_only" {
  let result = sample_result()
  let problems = ["证据 c1 指向不存在的验收项：ghost"]
  // JSON：chain_problems 带明细
  let json = render_chosen(result, "json", problems)
  assert_true(json.contains("ghost"))
  // Markdown：不含 chain_problems 字段（人读格式纯净）
  let md = render_chosen(result, "markdown", problems)
  assert_true(!md.contains("chain_problems"))
  assert_true(!md.contains("ghost"))
  // JUnit：不含 chain_problems（CI XML 纯净）
  let xml = render_chosen(result, "junit", problems)
  assert_true(!xml.contains("chain_problems"))
  assert_true(!xml.contains("ghost"))
}

///|
/// P5-6 集成锁：render_chosen 未知格式回退 JSON（默认分支，与 parse_format
/// 的 fail-closed 不同——render 是已校验格式的渲染，未知回退不报错）。
test "render_chosen_unknown_format_falls_back_json" {
  let result = sample_result()
  let out = render_chosen(result, "toml", [])
  // 未知格式走默认分支（JSON）
  assert_true(out.contains("\"c1\""))
  assert_true(out.contains("\"contract\":\"demo\""))
}
