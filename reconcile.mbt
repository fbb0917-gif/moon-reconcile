///|
const MAX_CENTS : Int64 = 9007199254740991L

///|
priv enum Source {
  Orders
  Refunds
  Receipts
}

///|
fn Source::name(self : Source) -> String {
  match self {
    Orders => "orders"
    Refunds => "refunds"
    Receipts => "receipts"
  }
}

///|
fn Source::header(self : Source) -> Array[String] {
  match self {
    Orders => ["order_id", "amount_cents"]
    Refunds => ["refund_id", "order_id", "amount_cents"]
    Receipts => ["receipt_id", "order_id", "amount_cents"]
  }
}

///|
priv struct Entry {
  row : Int32
  id : String
  order_id : String
  amount : Int64?
}

///|
priv struct Diagnostic {
  code : String
  source : String
  rows : Array[Int32]
  id : String
  order_ids : Array[String]
}

///|
priv struct OrderState {
  mut gross : Int64
  mut refunds : Int64
  mut receipts : Int64
  mut reviewed : Bool
  mut overflowed : Bool
  order_rows : Array[Int32]
  refund_rows : Array[Int32]
  receipt_rows : Array[Int32]
}

///|
fn empty_order() -> OrderState {
  {
    gross: 0L,
    refunds: 0L,
    receipts: 0L,
    reviewed: false,
    overflowed: false,
    order_rows: [],
    refund_rows: [],
    receipt_rows: [],
  }
}

///|
fn amount_cents(s : String) -> Int64? {
  if s.is_empty() {
    return None
  }
  let mut n = 0L
  for c in s {
    let d = c.to_int() - 48
    if d < 0 || d > 9 {
      return None
    }
    let digit = d.to_int64()
    if n > (MAX_CENTS - digit) / 10L {
      return None
    }
    n = 10L * n + digit
  }
  Some(n)
}

///|
fn cell(cells : Array[String], i : Int32) -> String {
  if i < cells.length() {
    cells[i].trim().to_owned()
  } else {
    ""
  }
}

///|
fn read_entries(
  source : Source,
  input : String,
  diagnostics : Array[Diagnostic],
) -> Array[Entry] raise ReconcileError {
  let records = csv_records(input, source.name())
  let expected = source.header()
  guard records.length() > 0 && records[0].cells == expected else {
    let supported = expected.join(",")
    raise InputError("\{source.name()}: expected exact CSV header \{supported}")
  }
  let result = []
  for i = 1; i < records.length(); i = i + 1 {
    let rec = records[i]
    let id = cell(rec.cells, 0)
    let order_id = if source is Orders { id } else { cell(rec.cells, 1) }
    let amount = if rec.cells.length() == expected.length() &&
      id != "" &&
      order_id != "" {
      amount_cents(cell(rec.cells, expected.length() - 1))
    } else {
      None
    }
    if amount is None {
      diagnostics.push({
        code: "invalid_row",
        source: source.name(),
        rows: [rec.line],
        id,
        order_ids: if order_id == "" {
          []
        } else {
          [order_id]
        },
      })
    }
    result.push({ row: rec.line, id, order_id, amount, })
  }
  result
}

///|
fn order_ids_of(group : Array[Entry]) -> Array[String] {
  let unique : Map[String, Bool] = Map([])
  for entry in group {
    if entry.order_id != "" {
      unique[entry.order_id] = true
    }
  }
  let list = unique.keys().collect()
  list.sort()
  list
}

///|
fn flag(orders : Map[String, OrderState], id : String) -> Unit {
  if orders.get(id) is Some(found) {
    found.reviewed = true
  }
}

///|
fn add_value(source : Source, found : OrderState, value : Int64) -> Bool {
  match source {
    Orders => found.gross = value
    Refunds =>
      if found.refunds > MAX_CENTS - value {
        return false
      } else {
        found.refunds += value
      }
    Receipts =>
      if found.receipts > MAX_CENTS - value {
        return false
      } else {
        found.receipts += value
      }
  }
  true
}

///|
fn handle(
  source : Source,
  entries : Array[Entry],
  orders : Map[String, OrderState],
  diagnostics : Array[Diagnostic],
) -> Unit {
  let by_id : Map[String, Array[Entry]] = Map([])
  for entry in entries {
    if source is Orders &&
      entry.order_id != "" &&
      orders.get(entry.order_id) is None {
      orders[entry.order_id] = empty_order()
    }
    match orders.get(entry.order_id) {
      Some(found) => {
        match source {
          Orders => found.order_rows.push(entry.row)
          Refunds => found.refund_rows.push(entry.row)
          Receipts => found.receipt_rows.push(entry.row)
        }
        if entry.amount is None {
          found.reviewed = true
        }
      }
      None =>
        if entry.order_id != "" && !(source is Orders) {
          diagnostics.push({
            code: if source is Refunds {
              "orphan_refund"
            } else {
              "orphan_receipt"
            },
            source: source.name(),
            rows: [entry.row],
            id: entry.id,
            order_ids: [entry.order_id],
          })
        }
    }
    if entry.id != "" {
      match by_id.get(entry.id) {
        Some(group) => group.push(entry)
        None => by_id[entry.id] = [entry]
      }
    }
  }
  let ids = by_id.keys().collect()
  ids.sort()
  for id in ids {
    let group = by_id[id]
    let first = group[0]
    let mut identical = first.amount is Some(_)
    for entry in group {
      if entry.order_id != first.order_id || entry.amount != first.amount {
        identical = false
      }
    }
    let rows = group.map(entry => entry.row)
    let order_ids = order_ids_of(group)
    if group.length() > 1 {
      diagnostics.push({
        code: if identical {
          "exact_duplicate"
        } else {
          "conflicting_duplicate"
        },
        source: source.name(),
        rows,
        id,
        order_ids,
      })
      if !identical {
        for order_id in order_ids {
          flag(orders, order_id)
        }
        continue
      }
    }
    if (first.amount, orders.get(first.order_id)) is (Some(value), Some(found)) {
      if !add_value(source, found, value) {
        found.reviewed = true
        found.overflowed = true
        diagnostics.push({
          code: "overflow",
          source: source.name(),
          rows,
          id,
          order_ids,
        })
      }
    }
  }
}

///|
fn cents_json(n : Int64) -> Json {
  Json::number(n.to_double(), repr=n.to_string())
}

///|
fn int_rows_json(rows : Array[Int32]) -> Json {
  Json::array(rows.map(row => Json::number(row.to_double())))
}

///|
fn diagnostic_json(d : Diagnostic) -> Json {
  (
    {
      "code": Json::string(d.code),
      "source": Json::string(d.source),
      "rows": int_rows_json(d.rows),
      "id": Json::string(d.id),
      "order_ids": Json::array(d.order_ids.map(id => Json::string(id))),
    } : Json)
}

///|
fn result_for(
  id : String,
  order : OrderState,
  diagnostics : Array[Diagnostic],
) -> Json {
  let expected = order.gross - order.refunds
  let difference = order.receipts - expected
  if expected < 0L {
    order.reviewed = true
    diagnostics.push({
      code: "refund_exceeds_order",
      source: "refunds",
      rows: order.refund_rows,
      id,
      order_ids: [id],
    })
  }
  if difference > MAX_CENTS || difference < -MAX_CENTS {
    order.overflowed = true
    order.reviewed = true
    diagnostics.push({
      code: "overflow",
      source: "summary",
      rows: [],
      id,
      order_ids: [id],
    })
  }
  let status = if order.reviewed {
    "needs_review"
  } else if difference == 0L {
    "balanced"
  } else if difference < 0L {
    "short"
  } else {
    "over"
  }
  (
    {
      "order_id": Json::string(id),
      "order_cents": cents_json(order.gross),
      "refund_cents": if order.overflowed {
        Json::null()
      } else {
        cents_json(order.refunds)
      },
      "receipt_cents": if order.overflowed {
        Json::null()
      } else {
        cents_json(order.receipts)
      },
      "expected_cents": if order.overflowed {
        Json::null()
      } else {
        cents_json(expected)
      },
      "difference_cents": if order.overflowed {
        Json::null()
      } else {
        cents_json(difference)
      },
      "status": Json::string(status),
      "order_rows": int_rows_json(order.order_rows),
      "refund_rows": int_rows_json(order.refund_rows),
      "receipt_rows": int_rows_json(order.receipt_rows),
    } : Json)
}

///|
/// Reconcile three UTF-8 CSV strings. Returns JSON with deterministic rows and
/// diagnostics. See the README for headers and machine-readable semantics.
pub fn reconcile(
  orders_csv : String,
  refunds_csv : String,
  receipts_csv : String,
) -> Result[Json, String] {
  let diagnostics : Array[Diagnostic] = []
  let orders : Map[String, OrderState] = Map([])
  let report = try {
    let order_entries = read_entries(Orders, orders_csv, diagnostics)
    let refund_entries = read_entries(Refunds, refunds_csv, diagnostics)
    let receipt_entries = read_entries(Receipts, receipts_csv, diagnostics)
    handle(Orders, order_entries, orders, diagnostics)
    handle(Refunds, refund_entries, orders, diagnostics)
    handle(Receipts, receipt_entries, orders, diagnostics)
    let ids = orders.keys().collect()
    ids.sort()
    let rows = ids.map(id => result_for(id, orders[id], diagnostics))
    (
      {
        "rows": Json::array(rows),
        "issues": Json::array(diagnostics.map(diagnostic_json)),
      } : Json)
  } catch {
    InputError(message) => return Err(message)
  }
  Ok(report)
}
