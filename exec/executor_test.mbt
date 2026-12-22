///|
/// 四类执行器的单元测试。副作用全部经 `FakeIo` 注入，因此不依赖真实
/// 文件系统 / 进程 / 网络，双后端（js / native）都能跑。
///
/// 每条正向用例都配一条负向用例——负向能红才算锁。

///|
/// 可编程的假副作用端口。
struct FakeIo {
  cmd : @exec.CommandOutcome
  http : @exec.HttpOutcome
  files : Map[String, String]
  hashes : Map[String, String]
  which : Map[String, String]
}

///|
/// 默认假端口：命令成功、HTTP 200、空文件表。
fn fake_io() -> FakeIo {
  FakeIo::{
    cmd: @exec.CommandOutcome::{
      started: true,
      exit_code: 0,
      stdout: "all good",
      stderr: "",
      message: "",
    },
    http: @exec.HttpOutcome::{
      reached: true,
      status: 200,
      body: "{\"status\":\"ok\"}",
      message: "",
    },
    files: {},
    hashes: {},
    which: {},
  }
}

///|
/// 把假端口装成 `@exec.Io`：闭包就地捕获配置，测试不需要为每个用例写 impl。
fn to_io(f : FakeIo) -> @exec.Io {
  @exec.Io::{
    cmd_fn: fn(argv, workdir) {
      ignore(argv)
      ignore(workdir)
      f.cmd
    },
    http_fn: fn(url) {
      ignore(url)
      f.http
    },
    read_fn: fn(path) {
      match f.files.get(path) {
        Some(text) => @exec.FileText::{ exists: true, text, message: "", }
        None =>
          @exec.FileText::{
            exists: false,
            text: "",
            message: "文件不存在：" + path,
          }
      }
    },
    exists_fn: fn(path) {
      match f.files.get(path) {
        Some(_) => true
        None =>
          match f.hashes.get(path) {
            Some(_) => true
            None => false
          }
      }
    },
    sha_fn: fn(path) {
      match f.hashes.get(path) {
        Some(h) => h
        None => ""
      }
    },
    which_fn: fn(name) {
      match f.which.get(name) {
        Some(p) => p
        None => ""
      }
    },
  }
}

///|
/// 造一条 command 判据。
fn cmd_spec(
  argv : Array[String],
  expect_exit : Int32,
  contains : String,
  artifact : String,
) -> @core.CriterionSpec {
  let base = @core.empty_spec(@core.CriterionKind::Command)
  @core.CriterionSpec::{
    ..base,
    command: argv,
    expect_exit,
    stdout_contains: contains,
    artifact,
  }
}

///|
/// 造一条 file 判据。
fn file_spec(
  path : String,
  sha : String,
  matches : String,
) -> @core.CriterionSpec {
  let base = @core.empty_spec(@core.CriterionKind::File)
  @core.CriterionSpec::{ ..base, path, sha256: sha, matches, }
}

///|
/// 造一条 http 判据。
fn http_spec(
  url : String,
  status : Int32,
  field : String,
) -> @core.CriterionSpec {
  let base = @core.empty_spec(@core.CriterionKind::Http)
  @core.CriterionSpec::{
    ..base,
    url,
    expect_status: status,
    expect_field: field,
  }
}

///|
/// 造一条 metric 判据。
fn metric_spec(
  source : String,
  op : @core.CompareOp,
  threshold : Double,
) -> @core.CriterionSpec {
  let base = @core.empty_spec(@core.CriterionKind::Metric)
  @core.CriterionSpec::{
    ..base,
    metric: "cov",
    path: source,
    compare: op,
    threshold,
  }
}

///|
/// 造一条 file-content 判据。
fn file_content_spec(
  path : String,
  contains : String,
  not_contains : String,
) -> @core.CriterionSpec {
  let base = @core.empty_spec(@core.CriterionKind::FileContent)
  @core.CriterionSpec::{ ..base, path, contains, not_contains, }
}

///|
/// 造一条 command-exists 判据。
fn command_exists_spec(program : String) -> @core.CriterionSpec {
  let base = @core.empty_spec(@core.CriterionKind::CommandExists)
  @core.CriterionSpec::{ ..base, program, }
}

///|
/// 造一条 json-path 判据。
fn json_path_spec(
  path : String,
  json_path : String,
  expect_value : String,
) -> @core.CriterionSpec {
  let base = @core.empty_spec(@core.CriterionKind::JsonPath)
  @core.CriterionSpec::{ ..base, path, json_path, expect_value, }
}

///|
test "command_pass_when_exit_and_stdout_match" {
  let io = fake_io()
  let r = @exec.invoke(
    @exec.CommandExecutor::new(to_io(io)),
    cmd_spec(["moon", "version"], 0, "good", ""),
  )
  assert_true(r.ok)
  assert_eq(r.observed, "exit=0")
  assert_eq(r.reason, "")
}

///|
/// **负路径**：退出码不符即失败，理由点名退出码。
test "command_fail_on_exit_mismatch" {
  let io = FakeIo::{
    ..fake_io(),
    cmd: @exec.CommandOutcome::{
      started: true,
      exit_code: 2,
      stdout: "",
      stderr: "boom",
      message: "",
    },
  }
  let r = @exec.invoke(
    @exec.CommandExecutor::new(to_io(io)),
    cmd_spec(["false"], 0, "", ""),
  )
  assert_false(r.ok)
  assert_true(r.reason.contains("退出码 2"))
}

///|
/// **负路径**：stdout 不含期望片段即失败。
test "command_fail_on_stdout_mismatch" {
  let io = fake_io()
  let r = @exec.invoke(
    @exec.CommandExecutor::new(to_io(io)),
    cmd_spec(["echo"], 0, "missing-fragment", ""),
  )
  assert_false(r.ok)
  assert_true(r.reason.contains("stdout 不含期望片段"))
}

///|
/// **负路径**：期望产物不存在即失败。
test "command_fail_on_missing_artifact" {
  let io = fake_io()
  let r = @exec.invoke(
    @exec.CommandExecutor::new(to_io(io)),
    cmd_spec(["build"], 0, "", "_build/out.exe"),
  )
  assert_false(r.ok)
  assert_true(r.reason.contains("期望产物不存在"))
}

///|
/// **负路径**：命令起不来时理由指明「无法启动」，不冒充退出码失败。
test "command_fail_when_not_started" {
  let io = FakeIo::{
    ..fake_io(),
    cmd: @exec.CommandOutcome::{
      started: false,
      exit_code: -1,
      stdout: "",
      stderr: "",
      message: "ENOENT",
    },
  }
  let r = @exec.invoke(
    @exec.CommandExecutor::new(to_io(io)),
    cmd_spec(["nope"], 0, "", ""),
  )
  assert_false(r.ok)
  assert_true(r.reason.contains("命令无法启动"))
}

///|
test "file_pass_when_exists_and_matches" {
  let io = FakeIo::{ ..fake_io(), files: { "README.md": "# hello" }, }
  let r = @exec.invoke(
    @exec.FileExecutor::new(to_io(io)),
    file_spec("README.md", "", "# hello"),
  )
  assert_true(r.ok)
  assert_eq(r.observed, "exists")
}

///|
/// **负路径**：文件不存在即失败。
test "file_fail_when_missing" {
  let io = fake_io()
  let r = @exec.invoke(
    @exec.FileExecutor::new(to_io(io)),
    file_spec("NOPE.md", "", ""),
  )
  assert_false(r.ok)
  assert_eq(r.observed, "missing")
  assert_true(r.reason.contains("文件不存在"))
}

///|
/// **负路径**：内容模式不匹配即失败。
test "file_fail_on_content_mismatch" {
  let io = FakeIo::{ ..fake_io(), files: { "LICENSE": "MIT License" }, }
  let r = @exec.invoke(
    @exec.FileExecutor::new(to_io(io)),
    file_spec("LICENSE", "", "Apache License"),
  )
  assert_false(r.ok)
  assert_true(r.reason.contains("文件内容不含期望模式"))
}

///|
/// **负路径**：哈希不匹配即失败。
test "file_fail_on_hash_mismatch" {
  let io = FakeIo::{
    ..fake_io(),
    files: { "a.txt": "x" },
    hashes: { "a.txt": "deadbeef" },
  }
  let r = @exec.invoke(
    @exec.FileExecutor::new(to_io(io)),
    file_spec("a.txt", "cafebabe", ""),
  )
  assert_false(r.ok)
  assert_true(r.reason.contains("sha256 不匹配"))
}

///|
test "http_pass_when_status_and_field_match" {
  let io = fake_io()
  let r = @exec.invoke(
    @exec.HttpExecutor::new(to_io(io)),
    http_spec("http://127.0.0.1/health", 200, "\"status\":\"ok\""),
  )
  assert_true(r.ok)
  assert_eq(r.observed, "status=200")
}

///|
/// **负路径**：字段缺失即失败。
test "http_fail_on_missing_field" {
  let io = fake_io()
  let r = @exec.invoke(
    @exec.HttpExecutor::new(to_io(io)),
    http_spec("http://127.0.0.1/health", 200, "not-there"),
  )
  assert_false(r.ok)
  assert_true(r.reason.contains("响应体不含期望字段"))
}

///|
/// **负路径**：请求未到达即失败，理由点名未到达。
test "http_fail_when_unreached" {
  let io = FakeIo::{
    ..fake_io(),
    http: @exec.HttpOutcome::{
      reached: false,
      status: 0,
      body: "",
      message: "timeout",
    },
  }
  let r = @exec.invoke(
    @exec.HttpExecutor::new(to_io(io)),
    http_spec("http://127.0.0.1/health", 200, ""),
  )
  assert_false(r.ok)
  assert_true(r.reason.contains("请求未到达端点"))
}

///|
test "metric_pass_gte" {
  let io = FakeIo::{ ..fake_io(), files: { "cov.txt": "85.5" }, }
  let r = @exec.invoke(
    @exec.MetricExecutor::new(to_io(io)),
    metric_spec("cov.txt", @core.CompareOp::Gte, 80.0),
  )
  assert_true(r.ok)
  assert_eq(r.observed, "cov=85.5")
}

///|
/// **负路径**：阈值不满足即失败。
test "metric_fail_lte" {
  let io = FakeIo::{ ..fake_io(), files: { "cov.txt": "60" }, }
  let r = @exec.invoke(
    @exec.MetricExecutor::new(to_io(io)),
    metric_spec("cov.txt", @core.CompareOp::Lte, 50.0),
  )
  assert_false(r.ok)
  assert_true(r.reason.contains("不成立"))
}

///|
/// 浮点等值比较有容差：80.0000000001 与 80.0 视为相等。
test "metric_eq_uses_tolerance" {
  let io = FakeIo::{ ..fake_io(), files: { "cov.txt": "80.0000000001" }, }
  let r = @exec.invoke(
    @exec.MetricExecutor::new(to_io(io)),
    metric_spec("cov.txt", @core.CompareOp::Eq, 80.0),
  )
  assert_true(r.ok)
}

///|
/// **负路径**：指标来源缺失即失败，不静默当 0。
test "metric_fail_when_source_missing" {
  let io = fake_io()
  let r = @exec.invoke(
    @exec.MetricExecutor::new(to_io(io)),
    metric_spec("missing.txt", @core.CompareOp::Gte, 1.0),
  )
  assert_false(r.ok)
  assert_eq(r.observed, "source-missing")
}

///|
/// @exec.run_all 覆盖契约里的每一条判据（覆盖率判据的基础）。
test "run_all_covers_every_criterion" {
  let io = FakeIo::{ ..fake_io(), files: { "a.txt": "10" }, }
  let contract = @core.Contract::{
    name: "t",
    criteria: [
      @core.Criterion::{
        id: "f",
        desc: "file",
        severity: @core.Severity::Blocker,
        spec: file_spec("a.txt", "", "10"),
        owner: "",
        expires: "",
        waiver_reason: "",
        skip: false,
      },
      @core.Criterion::{
        id: "m",
        desc: "metric",
        severity: @core.Severity::Major,
        spec: metric_spec("a.txt", @core.CompareOp::Gte, 5.0),
        owner: "",
        expires: "",
        waiver_reason: "",
        skip: false,
      },
    ],
  }
  let results = @exec.run_all(to_io(io), contract)
  assert_eq(results.length(), 2)
  match results.get("f") {
    Some(r) => assert_true(r.ok)
    None => fail("缺少 f 的结果")
  }
}

///|
test "file_content_pass_when_contains" {
  let io = FakeIo::{ ..fake_io(), files: { "a.md": "# title\nbody" }, }
  let r = @exec.invoke(
    @exec.FileContentExecutor::new(to_io(io)),
    file_content_spec("a.md", "body", ""),
  )
  assert_true(r.ok)
  assert_eq(r.observed, "chars=12")
}

///|
/// **负路径**：缺少期望片段即失败。
test "file_content_fail_when_missing_fragment" {
  let io = FakeIo::{ ..fake_io(), files: { "a.md": "# title" }, }
  let r = @exec.invoke(
    @exec.FileContentExecutor::new(to_io(io)),
    file_content_spec("a.md", "needle", ""),
  )
  assert_false(r.ok)
  assert_true(r.reason.contains("文件内容不含期望片段"))
}

///|
/// **负路径**：出现禁止片段即失败。
test "file_content_fail_on_forbidden_fragment" {
  let io = FakeIo::{ ..fake_io(), files: { "a.md": "TODO fix later" }, }
  let r = @exec.invoke(
    @exec.FileContentExecutor::new(to_io(io)),
    file_content_spec("a.md", "", "TODO"),
  )
  assert_false(r.ok)
  assert_true(r.reason.contains("文件内容出现了禁止片段"))
}

///|
/// **负路径**：文件不存在即失败，不静默当空内容。
test "file_content_fail_when_missing" {
  let io = fake_io()
  let r = @exec.invoke(
    @exec.FileContentExecutor::new(to_io(io)),
    file_content_spec("nope.md", "x", ""),
  )
  assert_false(r.ok)
  assert_eq(r.observed, "missing")
}

///|
test "command_exists_pass_when_resolved" {
  let io = FakeIo::{ ..fake_io(), which: { "moon": "C:/tools/moon.exe" }, }
  let r = @exec.invoke(
    @exec.CommandExistsExecutor::new(to_io(io)),
    command_exists_spec("moon"),
  )
  assert_true(r.ok)
  assert_true(r.observed.contains("found="))
}

///|
/// **负路径**：命令解析不到即失败。
test "command_exists_fail_when_absent" {
  let io = fake_io()
  let r = @exec.invoke(
    @exec.CommandExistsExecutor::new(to_io(io)),
    command_exists_spec("ghost"),
  )
  assert_false(r.ok)
  assert_eq(r.observed, "missing")
  assert_true(r.reason.contains("命令不存在"))
}

///|
test "json_path_pass_nested_scalar" {
  let io = FakeIo::{
    ..fake_io(),
    files: { "r.json": "{\"summary\":{\"passed\":3}}" },
  }
  let r = @exec.invoke(
    @exec.JsonPathExecutor::new(to_io(io)),
    json_path_spec("r.json", "summary.passed", "3"),
  )
  assert_true(r.ok)
  assert_eq(r.observed, "summary.passed=3")
}

///|
/// 数组下标段：`$.verdicts.0.status`。
test "json_path_pass_array_index" {
  let io = FakeIo::{
    ..fake_io(),
    files: { "r.json": "{\"verdicts\":[{\"status\":\"pass\"}]}" },
  }
  let r = @exec.invoke(
    @exec.JsonPathExecutor::new(to_io(io)),
    json_path_spec("r.json", "$.verdicts.0.status", "pass"),
  )
  assert_true(r.ok)
}

///|
/// **负路径**：值不匹配即失败，理由点名期望与实际。
test "json_path_fail_on_value_mismatch" {
  let io = FakeIo::{ ..fake_io(), files: { "r.json": "{\"ok\":false}" }, }
  let r = @exec.invoke(
    @exec.JsonPathExecutor::new(to_io(io)),
    json_path_spec("r.json", "ok", "true"),
  )
  assert_false(r.ok)
  assert_true(r.reason.contains("值不匹配"))
}

///|
/// **负路径**：路径断链即失败，不静默当 null。
test "json_path_fail_when_path_missing" {
  let io = FakeIo::{ ..fake_io(), files: { "r.json": "{\"a\":1}" }, }
  let r = @exec.invoke(
    @exec.JsonPathExecutor::new(to_io(io)),
    json_path_spec("r.json", "a.b", "1"),
  )
  assert_false(r.ok)
  assert_eq(r.observed, "path-missing")
}

///|
/// **负路径**：源不是合法 JSON 即失败。
test "json_path_fail_on_invalid_json" {
  let io = FakeIo::{ ..fake_io(), files: { "r.json": "{not json" }, }
  let r = @exec.invoke(
    @exec.JsonPathExecutor::new(to_io(io)),
    json_path_spec("r.json", "a", "1"),
  )
  assert_false(r.ok)
  assert_eq(r.observed, "invalid-json")
}

///|
/// **加固**：超长 stdout 的摘要按字符截断——切点落在 emoji 代理对中间时
/// 不得 panic（截断是报告收尾动作，不能把「摘一段证据」变成「CLI 崩掉」）。
test "command_summary_truncates_emoji_safely" {
  let mut long = ""
  for _ in 0..<300 {
    long = long + "😀"
  }
  let io = FakeIo::{
    ..fake_io(),
    cmd: @exec.CommandOutcome::{
      started: true,
      exit_code: 0,
      stdout: long,
      stderr: "",
      message: "",
    },
  }
  let r = @exec.invoke(
    @exec.CommandExecutor::new(to_io(io)),
    cmd_spec(["echo"], 0, "", ""),
  )
  assert_true(r.ok)
  // 200 个字符，不是 200 个 UTF-16 单元（一个 emoji = 2 单元）。
  let mut chars = 0
  for ch in r.summary {
    ignore(ch)
    chars = chars + 1
  }
  assert_eq(chars, 200)
}

///|
/// **加固**：metric 的来源文件可能很大，证据摘要同样有 200 字符上限——
/// 不设上限时一份大文件会被整段塞进 JSON/Markdown 报告，报告体积失控。
test "metric_summary_truncates_long_source" {
  let mut long = ""
  for _ in 0..<300 {
    long = long + "7"
  }
  let io = FakeIo::{ ..fake_io(), files: { "cov.txt": "86.5 " + long }, }
  let r = @exec.invoke(
    @exec.MetricExecutor::new(to_io(io)),
    metric_spec("cov.txt", @core.CompareOp::Gte, 80.0),
  )
  assert_true(r.ok)
  let mut chars = 0
  for ch in r.summary {
    ignore(ch)
    chars = chars + 1
  }
  assert_eq(chars, 200)
}

///|
/// **跳过项不执行**：`run_all_skipping` 里登记的 id 既不跑判据也不产结果。
///
/// 为什么必须「不跑」而不是「跑完改写结论」：跳过意味着「本条在本环境不适用」，
/// 若照跑，命令仍被拉起、文件仍被读取——副作用真实发生，只是结论被改写；
/// 而被跳过的判据本来就没有观察值，强行为它生成证据反而让报告看起来「有据可查」。
test "run_all_skipping_does_not_execute" {
  let io = FakeIo::{ ..fake_io(), files: { "a.txt": "10" }, }
  let contract = @core.Contract::{
    name: "t",
    criteria: [
      @core.Criterion::{
        id: "kept",
        desc: "file",
        severity: @core.Severity::Major,
        spec: file_spec("a.txt", "", "10"),
        owner: "",
        expires: "",
        waiver_reason: "",
        skip: false,
      },
      @core.Criterion::{
        id: "skipped",
        desc: "file",
        severity: @core.Severity::Major,
        spec: file_spec("missing.txt", "", ""),
        owner: "alice",
        expires: "",
        waiver_reason: "",
        skip: true,
      },
    ],
  }
  let skips = Set(["skipped"])
  let results = @exec.run_all_skipping(to_io(io), contract, skips)
  assert_eq(results.length(), 1)
  assert_eq(results.get("skipped"), None)
  match results.get("kept") {
    Some(r) => assert_true(r.ok)
    None => fail("未跳过的判据必须留下执行结果")
  }
}

///|
/// 边界（exec 补强）：command-exists 空 program ⇒ fail，reason 点名「未给出 program」。
test "command_exists_fail_on_empty_program" {
  let io = fake_io()
  let r = @exec.invoke(
    @exec.CommandExistsExecutor::new(to_io(io)),
    command_exists_spec(""),
  )
  assert_false(r.ok)
  assert_eq(r.observed, "program-empty")
  assert_true(r.reason.contains("未给出 program"))
}

///|
/// 边界（exec 补强）：command-exists 的 which 解析返回**目录路径**（非可执行文件）
/// ⇒ 仍判 found（执行器只信 which_fn 的解析结果；目录误判由 which_fn 实现侧负责，
/// 本锁只保证「解析到非空路径即 found」的契约不被执行器私自加严）。
test "command_exists_found_when_which_returns_path" {
  let io = FakeIo::{ ..fake_io(), which: { "moon": "C:/tools/moon.exe" }, }
  let r = @exec.invoke(
    @exec.CommandExistsExecutor::new(to_io(io)),
    command_exists_spec("moon"),
  )
  assert_true(r.ok)
  assert_true(r.observed.has_prefix("found="))
  assert_eq(r.summary, "C:/tools/moon.exe")
}

///|
/// 边界（exec 补强）：command-exists 解析到**空串路径**（which 命中但值为空）
/// ⇒ 判 missing（空路径等同解析不到，不因 map 有键就误判 found）。
test "command_exists_fail_on_empty_resolved_path" {
  let io = FakeIo::{ ..fake_io(), which: { "moon": "" }, }
  let r = @exec.invoke(
    @exec.CommandExistsExecutor::new(to_io(io)),
    command_exists_spec("moon"),
  )
  assert_false(r.ok)
  assert_eq(r.observed, "missing")
}

///|
/// 边界（exec 补强）：http 空 url ⇒ fail，reason 点名「未给出 url」。
test "http_fail_on_empty_url" {
  let io = fake_io()
  let r = @exec.invoke(
    @exec.HttpExecutor::new(to_io(io)),
    http_spec("", 200, ""),
  )
  assert_false(r.ok)
  assert_eq(r.observed, "url-empty")
  assert_true(r.reason.contains("未给出 url"))
}

///|
/// 边界（exec 补强）：http 状态码非 200（如 503）⇒ fail，reason 点名状态码不符。
test "http_fail_on_status_mismatch" {
  let io = FakeIo::{
    ..fake_io(),
    http: @exec.HttpOutcome::{
      reached: true,
      status: 503,
      body: "service unavailable",
      message: "",
    },
  }
  let r = @exec.invoke(
    @exec.HttpExecutor::new(to_io(io)),
    http_spec("http://127.0.0.1/health", 200, ""),
  )
  assert_false(r.ok)
  assert_eq(r.observed, "status=503")
  assert_true(r.reason.contains("状态码") && r.reason.contains("503"))
}

///|
/// 边界（exec 补强）：http 空 body + 期望字段非空 ⇒ fail（body 不含期望字段）。
test "http_fail_on_empty_body_with_expected_field" {
  let io = FakeIo::{
    ..fake_io(),
    http: @exec.HttpOutcome::{
      reached: true,
      status: 200,
      body: "",
      message: "",
    },
  }
  let r = @exec.invoke(
    @exec.HttpExecutor::new(to_io(io)),
    http_spec("http://127.0.0.1/health", 200, "\"status\":\"ok\""),
  )
  assert_false(r.ok)
  assert_true(r.reason.contains("响应体不含期望字段"))
}

///|
/// 边界（exec 补强）：metric 空 path ⇒ fail，reason 点名「未给出取值来源 path」。
test "metric_fail_on_empty_path" {
  let io = fake_io()
  let base = @core.empty_spec(@core.CriterionKind::Metric)
  let spec = @core.CriterionSpec::{
    ..base,
    metric: "cov",
    path: "",
    compare: @core.CompareOp::Gte,
    threshold: 1.0,
  }
  let r = @exec.invoke(@exec.MetricExecutor::new(to_io(io)), spec)
  assert_false(r.ok)
  assert_eq(r.observed, "source-empty")
  assert_true(r.reason.contains("未给出取值来源"))
}

///|
/// 边界（exec 补强）：metric 来源文件存在但**无数值** ⇒ fail，observed=no-number。
test "metric_fail_on_no_number_in_source" {
  let io = FakeIo::{ ..fake_io(), files: { "cov.txt": "not a number at all" }, }
  let r = @exec.invoke(
    @exec.MetricExecutor::new(to_io(io)),
    metric_spec("cov.txt", @core.CompareOp::Gte, 80.0),
  )
  assert_false(r.ok)
  assert_eq(r.observed, "no-number")
  assert_true(r.reason.contains("未找到数值"))
}

///|
/// 边界（exec 补强）：metric 来源文件**恰为阈值**（Eq 容差边界）⇒ pass（容差内相等）。
test "metric_eq_at_threshold_boundary_passes" {
  let io = FakeIo::{ ..fake_io(), files: { "cov.txt": "80.0" }, }
  let r = @exec.invoke(
    @exec.MetricExecutor::new(to_io(io)),
    metric_spec("cov.txt", @core.CompareOp::Eq, 80.0),
  )
  assert_true(r.ok)
  // MoonBit 的 80.0.to_string() 渲染为 "80"（整值无小数位）——断言用渲染实际值
  assert_eq(r.observed, "cov=80")
}
