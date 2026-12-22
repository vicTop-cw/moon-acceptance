///|
/// 证据模型测试：序列化 → 反序列化必须逐字段还原；损坏输入必须报错而不是返回空集合；
/// 溯源链（契约名 → 验收项 → 判据 → 证据 id）必须闭环，断链必须点名。

///|
fn sample_store() -> @evidence.EvidenceStore {
  let store = @evidence.EvidenceStore::new()
  ignore(
    store.append(@evidence.Evidence::{
      id: "c1@exit=0",
      contract_name: "demo",
      criterion_id: "c1",
      kind: @core.CriterionKind::Command,
      raw: "line1\nline2",
      summary: "exit=0",
      digest: "abc",
      observed_at: "",
    }),
  )
  ignore(
    store.append(@evidence.Evidence::{
      id: "c2@exists",
      contract_name: "demo",
      criterion_id: "c2",
      kind: @core.CriterionKind::File,
      raw: "README.md",
      summary: "exists",
      digest: "",
      observed_at: "",
    }),
  )
  store
}

///|
/// 造一份与 sample_store 对应的契约。
fn sample_contract(name : String) -> @core.Contract {
  @core.Contract::{
    name,
    criteria: [
      @core.Criterion::{
        id: "c1",
        desc: "命令判据",
        severity: @core.Severity::Blocker,
        spec: @core.empty_spec(@core.CriterionKind::Command),
        owner: "",
        expires: "",
        waiver_reason: "",
        skip: false,
      },
      @core.Criterion::{
        id: "c2",
        desc: "文件判据",
        severity: @core.Severity::Major,
        spec: @core.empty_spec(@core.CriterionKind::File),
        owner: "",
        expires: "",
        waiver_reason: "",
        skip: false,
      },
    ],
  }
}

///|
/// 造一条执行结果。
fn exec_result(
  kind : @core.CriterionKind,
  observed : String,
) -> @core.CriterionResult {
  @core.CriterionResult::{
    kind,
    ok: true,
    observed,
    summary: "sum",
    reason: "",
  }
}

///|
/// 序列化后再解析，字段逐一相等（含契约名与换行等需要转义的内容）。
test "evidence_roundtrip" {
  let store = sample_store()
  let text = store.to_json()
  match @evidence.EvidenceStore::from_json(text) {
    Ok(back) => {
      assert_eq(back.count(), 2)
      match back.get("c1@exit=0") {
        Some(e) => {
          assert_eq(e.contract_name, "demo")
          assert_eq(e.criterion_id, "c1")
          assert_eq(e.kind, @core.CriterionKind::Command)
          assert_eq(e.raw, "line1\nline2")
        }
        None => fail("反序列化后缺少 c1 证据")
      }
    }
    Err(msg) => fail("反序列化失败：" + msg)
  }
}

///|
/// **往返**：原始输出里的控制字符（ANSI ESC / NUL）必须能逐字节回来——
/// 证据是只写不删的留存数据，一个未转义的控制字节就让整份证据回读不了。
test "evidence_roundtrip_control_chars" {
  let store = @evidence.EvidenceStore::new()
  let raw = "\u{1b}[31m红\u{0}"
  ignore(
    store.append(@evidence.Evidence::{
      id: "c1@exit=1",
      contract_name: "demo",
      criterion_id: "c1",
      kind: @core.CriterionKind::Command,
      raw,
      summary: "exit=1",
      digest: "",
      observed_at: "",
    }),
  )
  let text = store.to_json()
  assert_true(text.contains("\\u001b"))
  assert_true(text.contains("\\u0000"))
  match @evidence.EvidenceStore::from_json(text) {
    Ok(back) =>
      match back.get("c1@exit=1") {
        Some(e) => assert_eq(e.raw, raw)
        None => fail("反序列化后缺少 c1 证据")
      }
    Err(msg) => fail("反序列化失败：" + msg)
  }
}

///|
/// **负路径**：载入时证据 id 重复必须报错——否则 `get` 静默命中旧记录，
/// 等于用新证据覆盖旧证据，违反「只写不删」。
test "evidence_from_json_rejects_duplicate_id" {
  let store = @evidence.EvidenceStore::new()
  ignore(
    store.append(@evidence.Evidence::{
      id: "c1@exit=0",
      contract_name: "demo",
      criterion_id: "c1",
      kind: @core.CriterionKind::Command,
      raw: "first",
      summary: "exit=0",
      digest: "",
      observed_at: "",
    }),
  )
  ignore(
    store.append(@evidence.Evidence::{
      id: "c1@exit=0",
      contract_name: "demo",
      criterion_id: "c1",
      kind: @core.CriterionKind::Command,
      raw: "second",
      summary: "exit=0",
      digest: "",
      observed_at: "",
    }),
  )
  match @evidence.EvidenceStore::from_json(store.to_json()) {
    Ok(_) => fail("重复证据 id 不应载入成功")
    Err(msg) => assert_true(msg.contains("证据 id 重复：c1@exit=0"))
  }
}

///|
/// **负路径**：非法 JSON 必须报错，不静默返回空集合。
test "evidence_from_bad_json" {
  match @evidence.EvidenceStore::from_json("{not json") {
    Ok(_) => fail("非法 JSON 不应解析成功")
    Err(_) => ()
  }
}

///|
/// **负路径**：缺 records 字段必须报错。
test "evidence_from_missing_records" {
  match @evidence.EvidenceStore::from_json("{}") {
    Ok(_) => fail("缺 records 不应解析成功")
    Err(msg) => assert_true(msg.contains("records"))
  }
}

///|
/// **负路径**：缺 contract_name 即断链，必须报错（不静默补空）。
test "evidence_from_missing_contract_name" {
  let text = "{\"records\":[{\"id\":\"x@1\",\"criterion_id\":\"x\",\"kind\":\"command\",\"raw\":\"r\",\"summary\":\"s\",\"digest\":\"\",\"observed_at\":\"\"}]}"
  match @evidence.EvidenceStore::from_json(text) {
    Ok(_) => fail("缺 contract_name 不应解析成功")
    Err(msg) => assert_true(msg.contains("contract_name"))
  }
}

///|
/// 证据只追加：append 后 count 递增，get 可取回。
test "evidence_append_only" {
  let store = @evidence.EvidenceStore::new()
  assert_eq(store.count(), 0)
  let id = store.append(@evidence.Evidence::{
    id: "x@1",
    contract_name: "demo",
    criterion_id: "x",
    kind: @core.CriterionKind::Metric,
    raw: "1",
    summary: "x=1",
    digest: "",
    observed_at: "",
  })
  assert_eq(id, "x@1")
  assert_eq(store.count(), 1)
  assert_true(store.get("x@1") is Some(_))
}

///|
/// **正向**：append_unique 在 id 唯一时追加成功。
test "evidence_append_unique_ok" {
  let store = sample_store()
  match
    store.append_unique(@evidence.Evidence::{
      id: "c3@ok",
      contract_name: "demo",
      criterion_id: "c3",
      kind: @core.CriterionKind::Metric,
      raw: "3",
      summary: "ok",
      digest: "",
      observed_at: "",
    }) {
    Ok(id) => {
      assert_eq(id, "c3@ok")
      assert_eq(store.count(), 3)
    }
    Err(msg) => fail("唯一 id 不应拒绝：" + msg)
  }
}

///|
/// **负路径**：append_unique 遇重复 id 必须报错且不落库（只写不删 = 不覆盖）。
test "evidence_append_unique_rejects_duplicate" {
  let store = sample_store()
  match
    store.append_unique(@evidence.Evidence::{
      id: "c1@exit=0",
      contract_name: "demo",
      criterion_id: "c1",
      kind: @core.CriterionKind::Command,
      raw: "覆盖尝试",
      summary: "覆盖尝试",
      digest: "",
      observed_at: "",
    }) {
    Ok(_) => fail("重复 id 不应追加成功")
    Err(msg) => assert_true(msg.contains("证据 id 重复"))
  }
  assert_eq(store.count(), 2)
  match store.get("c1@exit=0") {
    Some(e) => assert_eq(e.raw, "line1\nline2")
    None => fail("既有证据不应被覆盖")
  }
}

///|
/// 溯源链快照：契约名 / 验收项 / 判据 / 证据 id 四环齐全。
test "evidence_trace_has_four_links" {
  let store = sample_store()
  match store.get("c1@exit=0") {
    Some(e) => {
      let t = e.trace()
      assert_eq(t.contract_name, "demo")
      assert_eq(t.criterion_id, "c1")
      assert_eq(t.kind, "command")
      assert_eq(t.evidence_id, "c1@exit=0")
      let text = t.to_json()
      assert_true(text.contains("\"contract\":\"demo\""))
      assert_true(text.contains("\"criterion_id\":\"c1\""))
      assert_true(text.contains("\"kind\":\"command\""))
      assert_true(text.contains("\"evidence_id\":\"c1@exit=0\""))
    }
    None => fail("缺少 c1 证据")
  }
}

///|
/// **正向**：证据与契约、执行结果完全对齐 ⇒ 零断链问题。
test "evidence_chain_closed" {
  let store = sample_store()
  let contract = sample_contract("demo")
  let results = {
    "c1": exec_result(@core.CriterionKind::Command, "exit=0"),
    "c2": exec_result(@core.CriterionKind::File, "exists"),
  }
  let problems = store.verify_chain(contract, results)
  assert_eq(problems.length(), 0)
}

///|
/// **负路径**：执行结果无对应证据 ⇒ 点名该验收项。
test "evidence_chain_missing_record" {
  let store = @evidence.EvidenceStore::new()
  let contract = sample_contract("demo")
  let results = { "c1": exec_result(@core.CriterionKind::Command, "exit=0") }
  let problems = store.verify_chain(contract, results)
  assert_eq(problems.length(), 1)
  assert_true(problems[0].contains("c1"))
  assert_true(problems[0].contains("缺证据"))
}

///|
/// **负路径**：同一验收项下有记录、但判定引用的证据 id 不存在 ⇒ 仍算断链。
///
/// 只按 `criterion_id` 匹配会让「历史/手写的旧证据」冒充本次判定的证据：
/// 判定说 `c1@exit=0`，store 里却只有 `c1@stale`——链条各说各话。
test "evidence_chain_rejects_mismatched_evidence_id" {
  let store = @evidence.EvidenceStore::new()
  ignore(
    store.append(@evidence.Evidence::{
      id: "c1@stale",
      contract_name: "demo",
      criterion_id: "c1",
      kind: @core.CriterionKind::Command,
      raw: "旧记录",
      summary: "旧记录",
      digest: "",
      observed_at: "",
    }),
  )
  let results = { "c1": exec_result(@core.CriterionKind::Command, "exit=0") }
  let problems = store.verify_chain(sample_contract("demo"), results)
  assert_true(
    problems.any(fn(p) {
      p.contains("c1") && p.contains("c1@exit=0") && p.contains("缺证据")
    }),
  )
}

///|
/// **负路径**：证据指向契约里不存在的验收项 ⇒ 点名。
test "evidence_chain_unknown_criterion" {
  let store = @evidence.EvidenceStore::new()
  ignore(
    store.append(@evidence.Evidence::{
      id: "ghost@1",
      contract_name: "demo",
      criterion_id: "ghost",
      kind: @core.CriterionKind::Command,
      raw: "r",
      summary: "s",
      digest: "",
      observed_at: "",
    }),
  )
  let problems = store.verify_chain(sample_contract("demo"), {})
  assert_true(
    problems.any(fn(p) { p.contains("不存在的验收项：ghost") }),
  )
}

///|
/// **负路径**：证据契约名不符 / 判据种类不符 ⇒ 分别点名。
test "evidence_chain_name_and_kind_mismatch" {
  let store = @evidence.EvidenceStore::new()
  ignore(
    store.append(@evidence.Evidence::{
      id: "c1@bogus",
      contract_name: "other-contract",
      criterion_id: "c1",
      kind: @core.CriterionKind::Metric,
      raw: "r",
      summary: "s",
      digest: "",
      observed_at: "",
    }),
  )
  let problems = store.verify_chain(sample_contract("demo"), {})
  assert_true(
    problems.any(fn(p) {
      p.contains("的契约名 other-contract 与契约 demo 不符")
    }),
  )
  assert_true(
    problems.any(fn(p) { p.contains("的判据种类与验收项 c1 不符") }),
  )
}

///|
/// **负路径**：证据 id 必须等于 `<criterion_id>@<observed>`（规格 §6.1）。
///
/// 旧实现只校验「验收项存在」与「判据种类一致」两关：一条 id 写成 `stray-1`
/// 却挂在 `criterion_id = c1` 上的记录，两关全过、链条读作闭合，而按 id 回查
/// 根本找不回 c1 的观察值——溯源链在 id 这一环断掉却没有任何痕迹。
test "evidence_chain_rejects_misbound_id" {
  let store = @evidence.EvidenceStore::new()
  ignore(
    store.append(@evidence.Evidence::{
      id: "stray-1",
      contract_name: "demo",
      criterion_id: "c1",
      kind: @core.CriterionKind::Command,
      raw: "r",
      summary: "s",
      digest: "",
      observed_at: "",
    }),
  )
  let problems = store.verify_chain(sample_contract("demo"), {})
  assert_true(
    problems.any(fn(p) { p.contains("stray-1") && p.contains("不对应") }),
  )
}

///|
/// **正向**：符合 `<criterion_id>@<observed>` 形状的记录不被误报。
test "evidence_chain_accepts_well_bound_id" {
  let store = @evidence.EvidenceStore::new()
  ignore(
    store.append(@evidence.Evidence::{
      id: "c1@exit=0",
      contract_name: "demo",
      criterion_id: "c1",
      kind: @core.CriterionKind::Command,
      raw: "r",
      summary: "s",
      digest: "",
      observed_at: "",
    }),
  )
  let problems = store.verify_chain(sample_contract("demo"), {})
  assert_false(problems.any(fn(p) { p.contains("不对应") }))
}

///|
/// P2-2：**孤儿证据检测**——证据存在但无任何判定引用 ⇒ 点名「孤儿证据」。
/// 判定只认 `c.id@observed`；c1 有结果（引用 c1@exit=0），c2 无结果，
/// 而 store 里躺着 c2@exists——这条证据无人引用，是孤儿。
test "evidence_orphan_detected" {
  let store = sample_store() // c1@exit=0 + c2@exists
  let contract = sample_contract("demo") // c1 + c2
  // 只给 c1 执行结果 ⇒ c2@exists 成孤儿
  let results = { "c1": exec_result(@core.CriterionKind::Command, "exit=0") }
  let problems = store.verify_chain(contract, results)
  assert_true(
    problems.any(fn(p) { p.contains("孤儿证据") && p.contains("c2@exists") }),
  )
}

///|
/// P2-2：无孤儿时零孤儿告警（正向对照——全部证据被引用）。
test "evidence_no_orphan_when_all_referenced" {
  let store = sample_store() // c1@exit=0 + c2@exists
  let contract = sample_contract("demo")
  let results = {
    "c1": exec_result(@core.CriterionKind::Command, "exit=0"),
    "c2": exec_result(@core.CriterionKind::File, "exists"),
  }
  let problems = store.verify_chain(contract, results)
  assert_false(problems.any(fn(p) { p.contains("孤儿证据") }))
  assert_eq(problems.length(), 0)
}

///|
/// P5-4 证据时效：observed_at 为空 ⇒ stale（无时效证据不可信）。
test "evidence_stale_empty_observed_at_is_stale" {
  let store = sample_store() // 两条 observed_at 均空
  let stale = store.stale_ids("2027-01-01T00:00:00")
  assert_eq(stale.length(), 2)
  assert_true(stale.contains("c1@exit=0"))
  assert_true(stale.contains("c2@exists"))
}

///|
/// P5-4 证据时效：observed_at < now ⇒ stale；>= now ⇒ fresh。
test "evidence_stale_compares_observed_at_to_now" {
  let store = @evidence.EvidenceStore::new()
  ignore(
    store.append(@evidence.Evidence::{
      id: "old@exit=0",
      contract_name: "demo",
      criterion_id: "old",
      kind: @core.CriterionKind::Command,
      raw: "",
      summary: "",
      digest: "",
      observed_at: "2026-01-01T00:00:00",
    }),
  )
  ignore(
    store.append(@evidence.Evidence::{
      id: "fresh@exit=0",
      contract_name: "demo",
      criterion_id: "fresh",
      kind: @core.CriterionKind::Command,
      raw: "",
      summary: "",
      digest: "",
      observed_at: "2027-06-01T00:00:00",
    }),
  )
  let stale = store.stale_ids("2027-01-01T00:00:00")
  // old（2026-01）< now（2027-01）⇒ stale；fresh（2027-06）>= now ⇒ fresh
  assert_eq(stale.length(), 1)
  assert_eq(stale[0], "old@exit=0")
}

///|
/// P5-4 证据时效：边界——observed_at == now ⇒ fresh（>= 口径，不含等号于 stale）。
test "evidence_stale_equal_now_is_fresh" {
  let store = @evidence.EvidenceStore::new()
  ignore(
    store.append(@evidence.Evidence::{
      id: "eq@exit=0",
      contract_name: "demo",
      criterion_id: "eq",
      kind: @core.CriterionKind::Command,
      raw: "",
      summary: "",
      digest: "",
      observed_at: "2027-01-01T00:00:00",
    }),
  )
  let stale = store.stale_ids("2027-01-01T00:00:00")
  assert_eq(stale.length(), 0)
}
