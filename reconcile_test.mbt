///|
test "empty inputs with valid headers return empty arrays" {
  let result = @moon-reconcile.reconcile(
    "order_id,amount_cents\n", "refund_id,order_id,amount_cents\n", "receipt_id,order_id,amount_cents\n",
  )
  guard result is Ok(report) else {
    fail("valid empty inputs should be accepted")
  }
  inspect(report.stringify(), content="{\"rows\":[],\"issues\":[]}")
}

///|
test "reject reordered header instead of reading wrong money column" {
  let result = @moon-reconcile.reconcile(
    "amount_cents,order_id\n100,a\n", "refund_id,order_id,amount_cents\n", "receipt_id,order_id,amount_cents\n",
  )
  guard result is Err(message) else { fail("reordered header accepted") }
  inspect(
    message,
    content="orders: expected exact CSV header order_id,amount_cents",
  )
}

///|
test "reject malformed CSV quote" {
  let result = @moon-reconcile.reconcile(
    "order_id,amount_cents\n\"a,100", "refund_id,order_id,amount_cents\n", "receipt_id,order_id,amount_cents\n",
  )
  guard result is Err(message) else { fail("unclosed quote accepted") }
  inspect(message, content="orders: line 2: unclosed quote")
}

///|
test "preserve final record without line break" {
  let result = @moon-reconcile.reconcile(
    "order_id,amount_cents\nA,100", "refund_id,order_id,amount_cents\n", "receipt_id,order_id,amount_cents\nP,A,100",
  )
  guard result is Ok(report) else { fail("valid no-EOL input rejected") }
  guard report
    is {
      "rows": [
        {
          "order_id": String("A"),
          "receipt_cents": Number(100.0, ..),
          "status": String("balanced"),
          ..
        },
      ],
      "issues": [],
      ..
    } else {
    fail("final input row missing")
  }
}
