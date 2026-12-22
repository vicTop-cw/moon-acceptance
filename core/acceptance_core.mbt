///|
/// moon-acceptance / core
///
/// 判定内核的类型契约。**本包零 IO、零网络、零全局态**——这是「判定与执行分离」
/// 纪律的物理保证，也是它能被穷举测试、能作为 fist-mbt 包级依赖被 native 侧 import
/// 的前提（若 core 依赖 JS API，native 的 fist-mbt 就 import 不了，所谓依赖只剩进程调用）。
///
/// 本文件只定义类型与纯函数骨架，不含执行逻辑。执行器在 `exec` 包，经 trait 注入。

///|
/// 验收项的判据种类。每个值对应一类执行器，扩展新种类需同时改 `exec` 包的实现。
#derive(Eq, Debug)
pub(all) enum CriterionKind {
  /// 跑一条命令，按退出码与产物断言判定。
  Command
  /// 检查文件存在性、哈希与内容模式。
  File
  /// 请求一个 HTTP 端点，按状态码与响应字段判定。
  Http
  /// 读取一个数值指标，与阈值比较。
  Metric
  /// 检查文件内容：包含 / 不包含指定片段。
  FileContent
  /// 检查命令是否可被解析到（在 PATH 中或给定可执行路径）。
  CommandExists
  /// 读取 JSON 文件，按点分路径取标量并与期望值比较。
  JsonPath
}

///|
/// 严重级别。决定判定失败时对整体结论的影响。
#derive(Eq, Debug)
pub(all) enum Severity {
  /// 阻断级：任一 blocker 失败即整体失败。
  Blocker
  /// 重要级：计入失败，但不单独阻断。
  Major
  /// 次要级：计入失败，作为提醒。
  Minor
}

///|
/// 数值比较方向。
#derive(Eq, Debug)
pub(all) enum CompareOp {
  /// 大于等于。
  Gte
  /// 小于等于。
  Lte
  /// 等于（浮点容差内）。
  Eq
}

///|
/// 判定状态。
#derive(Eq, Debug)
pub(all) enum VerdictStatus {
  /// 通过：判据满足且有证据。
  Pass
  /// 失败：判据不满足，或缺证据。
  Fail
  /// 跳过：契约显式跳过该条。
  Skip
  /// 豁免：有 owner / 到期日 / 理由的已登记豁免。
  Waived
}

///|
/// 判据参数。刻意做成扁平结构：DSL 只支持声明式，不写任意脚本
/// （避免契约变成第二门语言）。
#derive(Eq, Debug)
pub(all) struct CriterionSpec {
  /// 判据种类。
  kind : CriterionKind
  /// 命令字面量（`Command` 用）。argv 形态，不经 shell。
  command : Array[String]
  /// 工作目录（`Command` 用）。
  workdir : String
  /// 期望退出码（`Command` 用）。
  expect_exit : Int32
  /// 期望 stdout 片段（`Command` 用）。
  stdout_contains : String
  /// 产物路径（`Command` 用，断言其存在）。
  artifact : String
  /// 目标文件路径（`File` 用）。
  path : String
  /// 期望哈希（`File` 用）。
  sha256 : String
  /// 期望内容模式（`File` 用）。
  matches : String
  /// 端点 URL（`Http` 用）。
  url : String
  /// 期望状态码（`Http` 用）。
  expect_status : Int32
  /// 期望字段值（`Http` 用，形如 `name=value`）。
  expect_field : String
  /// 指标名（`Metric` 用）。
  metric : String
  /// 比较方向（`Metric` 用）。
  compare : CompareOp
  /// 阈值（`Metric` 用）。
  threshold : Double
  /// 期望内容片段（`FileContent` 用）。
  contains : String
  /// 禁止出现的内容片段（`FileContent` 用）。
  not_contains : String
  /// 可执行命令名或路径（`CommandExists` 用）。
  program : String
  /// 点分 JSON 路径，如 `summary.passed` 或 `verdicts.0.status`（`JsonPath` 用）。
  json_path : String
  /// 期望的 JSON 标量值（`JsonPath` 用）。
  expect_value : String
}

///|
/// 单条判据的执行结果。**这是证据，不是结论**——结论由判定内核从它推导。
#derive(Eq, Debug)
pub(all) struct CriterionResult {
  /// 判据种类。
  kind : CriterionKind
  /// 是否满足判据。
  ok : Bool
  /// 人类可读的观察值（如退出码、状态码、实际哈希）。
  observed : String
  /// 归一化后的原始输出摘要。
  summary : String
  /// 失败原因；成功时为空串。
  reason : String
}

///|
/// 一条验收项的判定结论。
#derive(Eq, Debug)
pub(all) struct Verdict {
  /// 验收项 id。
  id : String
  /// 严重级别。
  severity : Severity
  /// 判定状态。
  status : VerdictStatus
  /// 判定理由（人读）。
  reason : String
  /// 绑定的证据记录 id；`status = Pass` 时**必定非空**——无证据不判通过。
  evidence_id : String
  /// 豁免登记时间（ISO-8601，调用方注入以保证可复现；非 Waived 为空串）。
  /// P2-3：「豁免到期提醒」的非时钟实现——判定内核不读时钟，但记录 waived_at
  /// 供外部调度器读取（见 ROADMAP P2-3）。
  waived_at : String
}

///|
/// 一条验收项。`spec` 是判据参数，`owner`/`expires`/`waiver_reason` 支撑豁免到期管理。
#derive(Eq, Debug)
pub(all) struct Criterion {
  /// 验收项 id，全契约内唯一。
  id : String
  /// 一句话描述。
  desc : String
  /// 严重级别。
  severity : Severity
  /// 判据参数。
  spec : CriterionSpec
  /// 责任人。
  owner : String
  /// 豁免到期日；空串表示无豁免。
  expires : String
  /// 豁免理由；空串表示无豁免。
  waiver_reason : String
  /// 契约显式跳过（`skip: true`）：本条在当前环境**不适用**，不执行、不取证据、不判红。
  ///
  /// 与豁免是两件事：豁免是「判据暂时不满足但先放行、到期销账」；跳过是「这条根本
  /// 不需要在本环境上判」。跳过项结论是 `Skip`，不计 pass 也不计 waived；
  /// **blocker 不允许跳过**（阻断门不能被自报跳过绕过），这条约束在解析层与
  /// `contract.validate` 两处同时把关。
  skip : Bool
}

///|
/// 一份契约的解析结果。
#derive(Eq, Debug)
pub(all) struct Contract {
  /// 契约名。
  name : String
  /// 验收项列表，顺序即报告顺序。
  criteria : Array[Criterion]
}

///|
/// 汇总。
#derive(Eq, Debug)
pub(all) struct Summary {
  /// 通过条数。
  passed : Int32
  /// 失败条数。
  failed : Int32
  /// 跳过条数。
  skipped : Int32
  /// 豁免条数。
  waived : Int32
  /// 是否有阻断级失败。
  has_blocker : Bool
}

///|
/// 覆盖率。
#derive(Eq, Debug)
pub(all) struct Coverage {
  /// 契约总条数。
  total : Int32
  /// 已产生判定的条数。
  judged : Int32
  /// 已登记豁免的条数（豁免不等于通过，也不等于未判定）。
  waived : Int32
  /// 按判据种类的覆盖计数（7 类各一项，顺序同 CriterionKind 变体序）。
  /// P2-1：coverage 矩阵——「七类判据各覆盖多少」的机器可读面。
  kind_counts : Array[Int32]
}

///|
/// 一次判定的完整结果：逐条结论 + 汇总 + 覆盖率。
#derive(Eq, Debug)
pub(all) struct RunResult {
  /// 契约名。
  contract_name : String
  /// 逐条判定。
  verdicts : Array[Verdict]
  /// 汇总。
  summary : Summary
  /// 验收项覆盖率：已判定条数 / 总条数。
  coverage : Coverage
}

///|
/// 构造一份空判据（供解析层与测试用）。
pub fn empty_spec(kind : CriterionKind) -> CriterionSpec {
  CriterionSpec::{
    kind,
    command: [],
    workdir: "",
    expect_exit: 0,
    stdout_contains: "",
    artifact: "",
    path: "",
    sha256: "",
    matches: "",
    url: "",
    expect_status: 200,
    expect_field: "",
    metric: "",
    compare: CompareOp::Gte,
    threshold: 0.0,
    contains: "",
    not_contains: "",
    program: "",
    json_path: "",
    expect_value: "",
  }
}

///|
/// CriterionKind → coverage.kind_counts 的数组索引（顺序同枚举变体序：
/// Command=0 / File=1 / Http=2 / Metric=3 / FileContent=4 / CommandExists=5 / JsonPath=6）。
fn kind_index(k : CriterionKind) -> Int32 {
  match k {
    CriterionKind::Command => 0
    CriterionKind::File => 1
    CriterionKind::Http => 2
    CriterionKind::Metric => 3
    CriterionKind::FileContent => 4
    CriterionKind::CommandExists => 5
    CriterionKind::JsonPath => 6
  }
}

///|
/// 判定内核入口：**纯函数**。输入契约与逐条执行结果，输出逐条判定。
///
/// 不做 IO、不读时钟、不取随机数——同样的输入必然得到同样的输出，
/// 这是「判定结果逐字节可复现」判据的实现基础。
///
/// 规则：
/// - 判据满足且有证据 ⇒ `Pass`；
/// - 判据不满足 ⇒ `Fail`，理由取执行结果的 `reason`；
/// - 判据满足但**缺证据** ⇒ `Fail`，理由写明缺证据（不允许无证据通过）；
/// - 契约登记了豁免 ⇒ `Waived`；
/// - 契约显式跳过 ⇒ `Skip`。
pub fn judge(
  contract : Contract,
  results : Map[String, CriterionResult],
  waivers : Map[String, Bool],
  skipped : Set[String],
) -> RunResult {
  let verdicts = []
  let mut passed = 0
  let mut failed = 0
  let mut skipped_n = 0
  let mut waived = 0
  let mut has_blocker = false
  let kind_counts = [0, 0, 0, 0, 0, 0, 0] // 7 类判据覆盖计数（顺序同 CriterionKind）
  for c in contract.criteria {
    let mut status = VerdictStatus::Fail
    let mut reason = ""
    let mut evidence_id = ""
    let mut waived_at = "" // P2-3：非 Waived 为空串；waiver 分支取 c.expires
    kind_counts[kind_index(c.spec.kind)] = kind_counts[kind_index(c.spec.kind)] +
      1
    if skipped.contains(c.id) {
      skipped_n = skipped_n + 1
      status = VerdictStatus::Skip
      reason = "契约显式跳过"
    } else if waivers.get(c.id) == Some(true) {
      waived = waived + 1
      status = VerdictStatus::Waived
      reason = if c.waiver_reason == "" {
        "已登记豁免"
      } else {
        c.waiver_reason
      }
      // P2-3：waived_at 非时钟实现——豁免登记时间取契约的 expires（调用方
      // 注入以保证可复现；判定内核不读时钟）。空 expires 时 waived_at 为空串。
      waived_at = c.expires
    } else {
      match results.get(c.id) {
        Some(r) =>
          if r.ok {
            if r.observed != "" {
              passed = passed + 1
              status = VerdictStatus::Pass
              reason = "判据满足且有证据"
              evidence_id = c.id + "@" + r.observed
            } else {
              failed = failed + 1
              status = VerdictStatus::Fail
              reason = "判据满足但缺少证据记录"
            }
          } else {
            failed = failed + 1
            status = VerdictStatus::Fail
            reason = r.reason
          }
        None => {
          failed = failed + 1
          status = VerdictStatus::Fail
          reason = "未产生执行结果：无证据不判通过"
        }
      }
    }
    if status == VerdictStatus::Fail && c.severity == Severity::Blocker {
      has_blocker = true
    }
    verdicts.push(Verdict::{
      id: c.id,
      severity: c.severity,
      status,
      reason,
      evidence_id,
      waived_at,
    })
  }
  let total = contract.criteria.length()
  let judged = verdicts.length()
  RunResult::{
    contract_name: contract.name,
    verdicts,
    summary: Summary::{
      passed,
      failed,
      skipped: skipped_n,
      waived,
      has_blocker,
    },
    coverage: Coverage::{ total, judged, waived, kind_counts, },
  }
}
