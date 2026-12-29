///|
priv suberror ReconcileError {
  InputError(String)
}

///|
priv struct CsvRecord {
  line : Int32
  cells : Array[String]
}

///|
priv enum CsvState {
  Start
  Unquoted
  Quoted
  Closed
}

///|
fn csv_records(
  input : String,
  source : String,
) -> Array[CsvRecord] raise ReconcileError {
  let chars = input.to_array()
  let out = []
  let mut cells : Array[String] = []
  let mut field : Array[Char] = []
  let mut state = Start
  let mut line = 1
  let mut start_line = 1
  let mut i = if chars.length() > 0 && chars[0].to_int() == 0xFEFF {
    1
  } else {
    0
  }
  let mut touched = false
  while i < chars.length() {
    let c = chars[i]
    i = i + 1
    if state is Quoted {
      if c == '"' {
        if i < chars.length() && chars[i] == '"' {
          field.push('"')
          i = i + 1
        } else {
          state = Closed
        }
      } else if c == '\r' || c == '\n' {
        field.push(c)
        if c == '\r' && i < chars.length() && chars[i] == '\n' {
          field.push('\n')
          i = i + 1
        }
        line = line + 1
      } else {
        field.push(c)
      }
    } else if c == ',' {
      cells.push(String::from_array(field))
      field = []
      state = Start
      touched = true
    } else if c == '\r' || c == '\n' {
      if c == '\r' && i < chars.length() && chars[i] == '\n' {
        i = i + 1
      }
      if touched {
        cells.push(String::from_array(field))
        out.push({ line: start_line, cells, })
      }
      field = []
      cells = []
      state = Start
      line = line + 1
      start_line = line
      touched = false
    } else {
      touched = true
      match state {
        Start =>
          if c == '"' {
            state = Quoted
          } else {
            field.push(c)
            state = Unquoted
          }
        Unquoted =>
          if c == '"' {
            raise InputError("\{source}: line \{line}: quote in unquoted field")
          } else {
            field.push(c)
          }
        Closed =>
          raise InputError(
            "\{source}: line \{line}: expected comma or end of record after quote",
          )
        Quoted => abort("unreachable CSV parser state")
      }
    }
  }
  if state is Quoted {
    raise InputError("\{source}: line \{start_line}: unclosed quote")
  }
  if touched {
    cells.push(String::from_array(field))
    out.push({ line: start_line, cells, })
  }
  out
}
