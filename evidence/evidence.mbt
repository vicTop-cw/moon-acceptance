///|
/// moon-acceptance / evidence
///
/// 证据模型。证据是**只写不删**的：每条判定绑一条证据记录，
/// 结论因此可回溯到当时的原始观察值。
///
/// 边界：本包**不做**签名、Merkle 根、审计哈希链——那是 `starlittle/MoonEvidence`
/// 与 `moonbit-evidence-bundle` 覆盖的层，本项目只做「证据记录 ↔ 判定」的绑定。

///|
/// 一条证据记录。
#derive(Eq, Debug)
pub(all) struct Evidence {
  /// 证据 id，与判定结论的 `evidence_id` 对应。
  id : String
  /// 产生该证据的契约名（溯源链第 1 环）。
  contract_name : String
  /// 产生该证据的判据 id（溯源链第 2 环）。
  criterion_id : String
  /// 判据种类。
  kind : @core.CriterionKind
  /// 原始输出（可能较长，完整留存）。
  raw : String
  /// 归一化摘要（短，供人读与报告引用）。
  summary : String
  /// 内容摘要值（哈希等，由具体执行器给出）。
  digest : String
  /// 产生时间戳（ISO-8601 字符串，由调用方注入以保证可复现）。
  observed_at : String
}

///|
/// 证据集合。只追加，不提供删除接口——「证据只写不删」。
#derive(Eq, Debug)
pub(all) struct EvidenceStore {
  records : Array[Evidence]
}

///|
/// 证据溯源链：契约名 → 验收项 → 判据 → 证据 id 的完整闭环。
#derive(Eq, Debug)
pub(all) struct EvidenceTrace {
  /// 契约名。
  contract_name : String
  /// 验收项 id。
  criterion_id : String
  /// 判据种类（DSL 字符串名）。
  kind : String
  /// 证据 id。
  evidence_id : String
}

///|
/// 新建空证据集合。
pub fn EvidenceStore::new() -> EvidenceStore {
  EvidenceStore::{ records: [], }
}

///|
/// 追加一条证据，返回其 id。
///
/// **低层接口**：不做唯一性校验。需要「只写不删且不覆盖」语义时用
/// `append_unique`——证据 id 重复会让 `get` 静默命中旧记录，等于用新证据
/// 覆盖旧证据，违反只写不删。
pub fn EvidenceStore::append(self : EvidenceStore, e : Evidence) -> String {
  self.records.push(e)
  e.id
}

///|
/// 追加一条证据并要求 id 唯一；重复 id 返回错误且**不落库**。
pub fn EvidenceStore::append_unique(
  self : EvidenceStore,
  e : Evidence,
) -> Result[String, String] {
  match self.get(e.id) {
    Some(_) => Err("证据 id 重复：" + e.id)
    None => Ok(self.append(e))
  }
}

///|
/// 取一条证据的溯源链快照。四个环节缺任何一环都是断链，不静默补空。
pub fn Evidence::trace(self : Evidence) -> EvidenceTrace {
  EvidenceTrace::{
    contract_name: self.contract_name,
    criterion_id: self.criterion_id,
    kind: kind_name(self.kind),
    evidence_id: self.id,
  }
}

///|
/// 按 id 取证据记录。
pub fn EvidenceStore::get(self : EvidenceStore, id : String) -> Evidence? {
  for r in self.records {
    if r.id == id {
      return Some(r)
    }
  }
  None
}

///|
/// 取全部证据记录。
pub fn EvidenceStore::all(self : EvidenceStore) -> Array[Evidence] {
  self.records
}

///|
/// 证据条数。
pub fn EvidenceStore::count(self : EvidenceStore) -> Int32 {
  self.records.length()
}

///|
/// P5-4 证据时效管理：列出比 `now` 更旧（stale）的证据 id。
///
/// **非时钟实现**（与 `waived_at` 同纪律）：判定/校验内核不读时钟，`now`
/// 由调用方注入（ISO-8601 字符串）以保证可复现。比较是**纯字符串字典序**
/// ——ISO-8601 的 `YYYY-MM-DDTHH:MM:SS` 形态字典序即时间序（同长度前提下）。
///
/// 口径：
/// - `observed_at == ""`（未注入时间戳）⇒ 视为 stale（无时效证据不可信）；
/// - `observed_at < now` ⇒ stale（证据比参考时刻旧）；
/// - `observed_at >= now` ⇒ fresh（不列出）。
///
/// 本函数只读，不改证据集合——「只写不删」不因时效检查而破坏。
pub fn EvidenceStore::stale_ids(
  self : EvidenceStore,
  now : String,
) -> Array[String] {
  let stale : Array[String] = []
  for e in self.records {
    if e.observed_at == "" || e.observed_at < now {
      stale.push(e.id)
    }
  }
  stale
}

///|
/// P5-4：在契约里按 id 找验收项。
fn find_criterion(contract : @core.Contract, id : String) -> @core.Criterion? {
  for c in contract.criteria {
    if c.id == id {
      return Some(c)
    }
  }
  None
}

///|
/// 校验证据溯源链闭环：契约名 → 验收项 → 判据 → 证据 id。
///
/// **返回全部断链问题**而非首个（与 `contract.validate` 同口径，一次报清）：
/// - 证据指向契约里不存在的验收项；
/// - 证据的契约名与契约不符；
/// - 证据的判据种类与验收项的 `spec.kind` 不符；
/// - 某个验收项有执行结果却没有对应证据。
///
/// 本函数只读，不改证据集合——「只写不删」不因校验而破坏。
pub fn EvidenceStore::verify_chain(
  self : EvidenceStore,
  contract : @core.Contract,
  results : Map[String, @core.CriterionResult],
) -> Array[String] {
  let problems = []
  for e in self.records {
    if e.id == "" {
      problems.push("证据 id 为空")
    } else if !e.id.has_prefix(e.criterion_id + "@") {
      // 规格 §6.1：证据 id 必须等于 `<criterion_id>@<observed>`。
      // 前缀不符说明这条记录被挂到了别的验收项上（手工写入、串了字段）——
      // 它可能连「验收项存在」和「判据种类一致」两关都过，链条看起来闭合，
      // 而 id 指向的却是另一条判据，回查时按 id 找不回自己的观察值。
      problems.push(
        "证据 " +
        e.id +
        " 的 id 与验收项 " +
        e.criterion_id +
        " 不对应（应为 <criterion_id>@<observed>）",
      )
    }
    if e.contract_name == "" {
      problems.push(
        "证据 " + e.id + " 缺少契约名（溯源链断在第 1 环）",
      )
    } else if e.contract_name != contract.name {
      problems.push(
        "证据 " +
        e.id +
        " 的契约名 " +
        e.contract_name +
        " 与契约 " +
        contract.name +
        " 不符",
      )
    }
    match find_criterion(contract, e.criterion_id) {
      None =>
        problems.push(
          "证据 " + e.id + " 指向不存在的验收项：" + e.criterion_id,
        )
      Some(c) =>
        if c.spec.kind != e.kind {
          problems.push(
            "证据 " +
            e.id +
            " 的判据种类与验收项 " +
            c.id +
            " 不符",
          )
        }
    }
  }
  for c in contract.criteria {
    match results.get(c.id) {
      Some(r) => {
        // 只按 criterion_id 匹配是不够的：同一条验收项下可以躺着多条 id 不同的
        // 证据（历史记录、手工写入），链条看起来「有记录」，而判定引用的
        // `c.id@observed` 那条根本不存在——判定与证据各说各话。
        // 因此要求「判定会用到的那个证据 id」必须真实存在。
        let expected = c.id + "@" + r.observed
        if self.get(expected) is None {
          problems.push(
            "验收项 " +
            c.id +
            " 有执行结果但缺证据记录：期望 " +
            expected,
          )
        }
      }
      None => ()
    }
  }
  // P2-2：孤儿证据检测——证据存在但无任何判定引用它。
  // 判定只认 `c.id@observed`（results 里有执行结果的验收项）；其余证据
  // （历史残留、手工写入、判据已删但证据未清）是孤儿——不报红但点名，
  // 供人工复核「这条证据为什么还在」。
  let referenced : Array[String] = []
  for c in contract.criteria {
    match results.get(c.id) {
      Some(r) => referenced.push(c.id + "@" + r.observed)
      None => ()
    }
  }
  for e in self.records {
    let mut is_referenced = false
    for rid in referenced {
      if e.id == rid {
        is_referenced = true
        break
      }
    }
    if !is_referenced && e.id != "" {
      problems.push(
        "孤儿证据 " +
        e.id +
        "：无判定引用（历史残留或判据已删，供人工复核）",
      )
    }
  }
  problems
}

///|
/// 判据种类 → DSL 里的字符串名（与 contract 包一致）。
fn kind_name(kind : @core.CriterionKind) -> String {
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
/// 字符串名 → 判据种类；未知名返回 None。
fn kind_of(name : String) -> @core.CriterionKind? {
  match name {
    "command" => Some(@core.CriterionKind::Command)
    "file" => Some(@core.CriterionKind::File)
    "http" => Some(@core.CriterionKind::Http)
    "metric" => Some(@core.CriterionKind::Metric)
    "file-content" => Some(@core.CriterionKind::FileContent)
    "command-exists" => Some(@core.CriterionKind::CommandExists)
    "json-path" => Some(@core.CriterionKind::JsonPath)
    _ => None
  }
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
/// JSON 字符串转义（只处理必需字符；证据内容可能含引号与换行）。
///
/// 退格与换页虽不常见，但同属 < 0x20 控制字符：原样写出即非法 JSON，
/// 且证据是「只写不删」的留存数据，坏一次就再也回读不回来。
/// 其余控制字符（含命令输出里的 ANSI ESC）同样走 `\u00XX`——留存的原始输出
/// 里带一个未转义的控制字节，整份证据就再也 `from_json` 不回来。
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
/// 单条证据 → JSON 对象文本。
pub fn Evidence::to_json(self : Evidence) -> String {
  "{\"id\":\"" +
  json_escape(self.id) +
  "\",\"contract_name\":\"" +
  json_escape(self.contract_name) +
  "\",\"criterion_id\":\"" +
  json_escape(self.criterion_id) +
  "\",\"kind\":\"" +
  kind_name(self.kind) +
  "\",\"raw\":\"" +
  json_escape(self.raw) +
  "\",\"summary\":\"" +
  json_escape(self.summary) +
  "\",\"digest\":\"" +
  json_escape(self.digest) +
  "\",\"observed_at\":\"" +
  json_escape(self.observed_at) +
  "\"}"
}

///|
/// 溯源链 → JSON 文本。四个环节全部带出，缺字段即不成立。
pub fn EvidenceTrace::to_json(self : EvidenceTrace) -> String {
  "{\"contract\":\"" +
  json_escape(self.contract_name) +
  "\",\"criterion_id\":\"" +
  json_escape(self.criterion_id) +
  "\",\"kind\":\"" +
  json_escape(self.kind) +
  "\",\"evidence_id\":\"" +
  json_escape(self.evidence_id) +
  "\"}"
}

///|
/// 证据集合 → JSON 文本（`{"records":[...]}`）。
///
/// 只序列化，不解出判定——判定结论由 `core` 从证据推导，本层不重算。
pub fn EvidenceStore::to_json(self : EvidenceStore) -> String {
  let parts = []
  for r in self.records {
    parts.push(r.to_json())
  }
  let mut body = ""
  let mut first = true
  for p in parts {
    if first {
      first = false
    } else {
      body = body + ","
    }
    body = body + p
  }
  "{\"records\":[" + body + "]}"
}

///|
/// 从 JSON 文本还原证据集合。失败带原因，不静默返回空集合。
pub fn EvidenceStore::from_json(text : String) -> Result[EvidenceStore, String] {
  let parsed = @json.parse(text) catch { _ => return Err("JSON 解析失败") }
  let obj = match parsed {
    @json.Json::Object(m) => m
    _ => return Err("顶层必须是 JSON 对象")
  }
  let arr = match obj.get("records") {
    Some(@json.Json::Array(a)) => a
    _ => return Err("缺少 records 数组")
  }
  let store = EvidenceStore::new()
  for item in arr {
    let m = match item {
      @json.Json::Object(m) => m
      _ => return Err("records 的每一项必须是对象")
    }
    let id = match string_field(m, "id") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let contract_name = match string_field(m, "contract_name") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let criterion_id = match string_field(m, "criterion_id") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let kind_text = match string_field(m, "kind") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let kind = match kind_of(kind_text) {
      Some(k) => k
      None => return Err("未知判据种类：" + kind_text)
    }
    let raw = match string_field(m, "raw") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let summary = match string_field(m, "summary") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let digest = match string_field(m, "digest") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let observed_at = match string_field(m, "observed_at") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    match
      store.append_unique(Evidence::{
        id,
        contract_name,
        criterion_id,
        kind,
        raw,
        summary,
        digest,
        observed_at,
      }) {
      Ok(_) => ()
      Err(msg) => return Err(msg)
    }
  }
  Ok(store)
}

///|
/// 取 JSON 对象的必填字符串字段。
fn string_field(
  m : Map[String, @json.Json],
  key : String,
) -> Result[String, String] {
  match m.get(key) {
    Some(@json.Json::String(s)) => Ok(s)
    Some(_) => Err("字段 " + key + " 必须是字符串")
    None => Err("缺少字段 " + key)
  }
}
