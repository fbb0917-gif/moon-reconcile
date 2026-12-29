///|
extern "js" fn read_utf8(path : String) -> FixedArray[String] =
  #| (path) => {
  #|   try {
  #|     const bytes = require('node:fs').readFileSync(path);
  #|     return ['', new TextDecoder('utf-8', { fatal: true }).decode(bytes)];
  #|   } catch (error) {
  #|     return [String(error.message), ''];
  #|   }
  #| }

///|
extern "js" fn print_error(message : String) -> Unit =
  #| (message) => console.error(message)

///|
fn read_input(label : String, path : String) -> String {
  let result = read_utf8(path)
  if result[0] != "" {
    print_error("\{label}: \{result[0]}")
    @env.exit(2)
  }
  result[1]
}

///|
fn main {
  let args = @env.args()
  if args.length() == 3 && args[2] == "--help" {
    println("Usage: moon-reconcile orders.csv refunds.csv receipts.csv")
    @env.exit(0)
  }
  if args.length() != 5 {
    print_error("Usage: moon-reconcile orders.csv refunds.csv receipts.csv")
    @env.exit(2)
  }
  let orders = read_input("orders", args[2])
  let refunds = read_input("refunds", args[3])
  let receipts = read_input("receipts", args[4])
  match @reconcile.reconcile(orders, refunds, receipts) {
    Ok(report) => println(report.stringify())
    Err(message) => {
      print_error(message)
      @env.exit(2)
    }
  }
}
