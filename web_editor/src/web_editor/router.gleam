import gleam/bit_array
import gleam/bool
import gleam/erlang/process
import gleam/http.{Get, Post}
import gleam/int
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/result.{try}
import gleam/string
import lustre/attribute
import lustre/element
import lustre/element/html
import pog
import web_editor/middleware
import web_editor/sql
import wisp.{type Request, type Response}

const char_0 = 48

const char_9 = 57

const css_edit =
  "body{
        font-family: monospace;
  }
  .id_readonly{
    background-color: #e0e0e0;
    color: #a0a0a0;
    cursor: not-allowed;
    border: 1px solid #ccc;
  }
  .description{
    width: 500px;
    height: 200px;
  },
  input[type='text2']{
    width: 400px;
    height: 150px;
  },
  input[type='int']{
    width: 75px;
  }
  input[name='name']{
    width: 400px;
  }
  input[name='short']{
    width: 400px;
  }
  input[name='symbol']{
    width: 18px;
    justify-content: center;
  }
  input[name='num_exits']{
    display: none;
  }
  .exit_list{
    list-style-type: none;
    margin: 15;
    padding: 0;
  }"

pub type Room {
  Room(data: RoomPageData, exits: List(sql.ExitGetRow))
}

pub type RoomPageData {
  RoomPageData(
    zone_id: String,
    room_id: String,
    x: String,
    y: String,
    z: String,
    name: String,
    description: String,
    symbol: String,
    zone_name: String,
  )
}

pub type Zone {
  Zone(zone: sql.ZoneGetRow, rooms: List(sql.ZoneRoomsGetRow))
}

type ItemParsed {
  ItemParsed(name: String, short: String, long: String, keywords: List(String))
}

type MobileParsed {
  MobileParsed(
    name: String,
    short: String,
    long: String,
    keywords: List(String),
  )
}

type RoomParsed {
  RoomParsed(
    zone_id: Int,
    name: String,
    desc: String,
    symbol: String,
    x: Int,
    y: Int,
    z: Int,
  )
}

type ExitInsert {
  ExitInsert(
    from_room_id: Int,
    to_room_id: Int,
    exit_keyword: Direction,
    door: Option(DoorInsert),
  )
}

pub type Error {
  Database(pog.QueryError)
  FormDataMissing(String)
  NotFound(String)
  WrongType(String)
}

pub type Direction {
  North
  South
  East
  West
}

pub type DoorInsert {
  DoorInsert(access_state: String)
}

pub fn handle_request(req: Request, db: process.Name(pog.Message)) -> Response {
  // Apply the middleware stack for this request/response.
  use req <- middleware.middleware(req)

  case wisp.path_segments(req), req.method {
    [], _ -> home_page(req)
    ["r"], Get -> new_room_page(req)
    ["r"], Post -> insert_room(req, db)
    ["r", room_id], Get -> {
      case room_get(room_id, db) {
        Ok(room) -> room_page(req, room)
        Error(error) -> wisp.bad_request(string.inspect(error))
      }
    }
    ["r", _id], Post -> update_room(req, db)
    ["i"], Get -> new_item_page(req)
    ["i"], Post -> insert_item(req, db)
    ["i", _id], Post -> update_item(req, db)
    ["i", item_id], Get -> {
      case item_get(item_id, db) {
        Ok(item) -> item_page(req, item)
        Error(error) -> wisp.bad_request(string.inspect(error))
      }
    }
    ["m"], Get -> new_mobile_page(req)
    ["m"], Post -> insert_mobile(req, db)
    ["m", _id], Post -> update_mobile(req, db)
    ["z", zone_id], Get -> {
      case zone_get(zone_id, db) {
        Ok(zone) -> zone_page(req, zone)
        Error(error) -> wisp.bad_request(string.inspect(error))
      }
    }
    _, _ -> wisp.not_found()
  }
}

fn room_get(
  room_id: String,
  db: process.Name(pog.Message),
) -> Result(Room, Error) {
  use id <- try(
    string_to_int(room_id)
    |> result.replace_error(WrongType("Invalid room id")),
  )
  let db = pog.named_connection(db)
  use r <- try(query1(sql.room_get(db, id), "Room"))
  use exits <- try(query_many(sql.exit_get(db, id)))
  let room =
    RoomPageData(
      zone_id: int.to_string(r.zone_id),
      room_id: int.to_string(r.room_id),
      x: int.to_string(r.x),
      y: int.to_string(r.y),
      z: int.to_string(r.z),
      name: r.name,
      description: r.description,
      symbol: r.symbol,
      zone_name: r.zone_name,
    )

  Ok(Room(data: room, exits:))
}

fn item_get(
  item_id: String,
  db: process.Name(pog.Message),
) -> Result(sql.ItemGetRow, Error) {
  use id <- try(
    string_to_int(item_id)
    |> result.replace_error(WrongType("Invalid item id")),
  )
  let db = pog.named_connection(db)
  use item <- try(query1(sql.item_get(db, id), "item"))
  Ok(item)
}

fn zone_get(
  zone_id: String,
  db: process.Name(pog.Message),
) -> Result(Zone, Error) {
  use id <- try(
    string_to_int(zone_id)
    |> result.replace_error(WrongType("Invalid zone id")),
  )
  let db = pog.named_connection(db)
  use zone <- try(query1(sql.zone_get(db, id), "Zone"))
  use rooms <- try(query_many(sql.zone_rooms_get(db, id)))
  Ok(Zone(zone:, rooms:))
}

fn home_page(req: Request) -> Response {
  use <- wisp.require_method(req, Get)

  html.div([], [
    html.h1([], [html.text("Online Creation")]),
    html.h2([], [html.text("To edit an existing object:")]),
    html.ul([], [
      html.li([], [html.text("/r/# Loads a room via an id for editing")]),
      html.li([], [html.text("/i/# Loads a item via an id for editing")]),
    ]),
    html.h2([], [html.text("To add a new object:")]),
    html.ul([], [
      html.li([], [html.a([attribute.href("/r")], [html.text("New Room")])]),
      html.li([], [html.a([attribute.href("/i")], [html.text("New Item")])]),
    ]),
  ])
  |> element.to_document_string
  |> wisp.html_response(200)
}

fn new_room_page(_req: Request) -> Response {
  let css =
    "
      body{
        font-family: monospace;
      }
      .id_readonly{
        background-color: #e0e0e0;
        color: #a0a0a0;
        cursor: not-allowed;
        border: 1px solid #ccc;
      }
      input[type='int']{
        width: 75px;
      }
      input[name='name']{
        width: 500px;
      }
      input[name='symbol']{
        width: 18px;
      }
      .description{
        height: 200px;
        width: 500px;
      }
    "

  element.fragment([
    html.head([], [html.style([], css)]),
    html.div([], [
      html.form([attribute.method("post")], [
        html.label([], [
          html.text("Id:"),
          html.input([
            attribute.type_("text"),
            attribute.class("id_readonly"),
            attribute.name("room_id"),
            attribute.readonly(True),
          ]),
        ]),
        html.label([], [
          html.text("Name:"),
          html.input([
            attribute.type_("int"),
            attribute.name("name"),
            attribute.placeholder("Insert Room Name Here"),
            attribute.required(True),
          ]),
        ]),
        html.div([], [
          html.label([], [html.text("Zone Id:")]),
          html.input([attribute.type_("int"), attribute.name("zone_id")]),
        ]),
        html.div([], [
          html.label([], [html.text("Description:")]),
          html.textarea(
            [
              attribute.name("description"),
              attribute.class("description"),
              attribute.placeholder("Insert room description here."),
              attribute.spellcheck(True),
              attribute.required(True),
            ],
            "",
          ),
        ]),
        html.div([], [
          html.label([], [
            html.text("Symbol:"),
            html.input([
              attribute.type_("text"),
              attribute.name("symbol"),
              attribute.maxlength(1),
              attribute.placeholder("."),
              attribute.required(True),
            ]),
          ]),
          html.label([], [
            html.text("x:"),
            html.input([
              attribute.type_("int"),
              attribute.name("x"),
              attribute.placeholder("0"),
              attribute.required(True),
            ]),
          ]),
          html.label([], [
            html.text("y:"),
            html.input([
              attribute.type_("int"),
              attribute.name("y"),
              attribute.placeholder("0"),
              attribute.required(True),
            ]),
          ]),
          html.label([], [
            html.text("z: "),
            html.input([
              attribute.type_("int"),
              attribute.name("z"),
              attribute.placeholder("0"),
              attribute.required(True),
            ]),
          ]),
        ]),
        html.input([attribute.type_("submit"), attribute.value("Update")]),
      ]),
    ]),
  ])
  |> element.to_document_string()
  |> wisp.html_response(200)
}

fn room_page(_req: Request, room: Room) -> Response {
  let RoomPageData(
    zone_id:,
    room_id:,
    symbol:,
    x:,
    y:,
    z:,
    name:,
    description:,
    zone_name:,
  ) = room.data

  let num_exits = int.to_string(list.length(room.exits))

  let exits =
    list.map(room.exits, fn(exit) {
      let to_room_id = int.to_string(exit.to_room_id)
      let door_symbol = case exit.door_id {
        Some(_) -> "+"
        None -> ""
      }

      html.li([], [
        html.input([
          attribute.type_("checkbox"),
          attribute.value(int.to_string(exit.exit_id)),
          attribute.name("delete_exit_id"),
        ]),
        html.a([attribute.href("/r/" <> to_room_id)], [
          html.text(door_symbol <> exit.keyword),
        ]),
      ])
    })

  let css =
    "body{
        font-family: monospace;
      }
      .id_readonly{
        background-color: #e0e0e0;
        color: #a0a0a0;
        cursor: not-allowed;
        border: 1px solid #ccc;
      }
      .description{
        width: 500px;
        height: 200px;
      }
      input[type='int']{
        width: 75px;
      }
      input[name='name']{
        width: 400px;
      }
      input[name='symbol']{
        width: 18px;
        justify-content: center;
      }
      input[name='num_exits']{
        display: none;
      }
      .exit_list{
        list-style-type: none;
        margin: 15;
        padding: 0;
      }"

  let html =
    html.div([], [
      html.head([], [html.style([], css)]),
      html.body([], [
        html.form([attribute.method("post")], [
          html.p([], [
            html.label([], [
              html.text("Id:"),
              html.input([
                attribute.type_("int"),
                attribute.class("id_readonly"),
                attribute.name("room_id"),
                attribute.readonly(True),
                attribute.value(room_id),
              ]),
            ]),
            html.label([], [
              html.text("Name:"),
              html.input([
                attribute.type_("text"),
                attribute.name("name"),
                attribute.required(True),
                attribute.value(name),
              ]),
            ]),
          ]),
          html.p([], [
            html.label([], [
              html.text("Zone Id:"),
              html.input([
                attribute.type_("int"),
                attribute.name("zone_id"),
                attribute.value(zone_id),
              ]),
            ]),
            html.label([], [
              html.text("Zone Name:"),
              html.input([
                attribute.type_("text"),
                attribute.name("zone_name"),
                attribute.required(True),
                attribute.value(zone_name),
                attribute.readonly(True),
              ]),
            ]),
          ]),
          html.p([], [
            html.label([], [
              html.text("Description:"),
              html.textarea(
                [
                  attribute.type_("text"),
                  attribute.class("description"),
                  attribute.name("description"),
                  attribute.maxlength(1024),
                  attribute.required(True),
                ],
                description,
              ),
            ]),
          ]),
          html.div([attribute.title("Click checkbox to delete exit.")], [
            html.text("Exits: Delete?"),
            html.ul([attribute.class("exit_list")], exits),
          ]),
          html.p([], [
            html.label([], [
              html.text("Symbol: "),
              html.input([
                attribute.type_("text"),
                attribute.name("symbol"),
                attribute.maxlength(1),
                attribute.value(symbol),
                attribute.required(True),
              ]),
            ]),
            html.label([], [
              html.text(" x: "),
              html.input([
                attribute.type_("int"),
                attribute.name("x"),
                attribute.value(x),
                attribute.required(True),
              ]),
            ]),
            html.label([], [
              html.text(" y: "),
              html.input([
                attribute.type_("int"),
                attribute.name("y"),
                attribute.value(y),
                attribute.required(True),
              ]),
            ]),
            html.label([], [
              html.text(" z: "),
              html.input([
                attribute.type_("int"),
                attribute.name("z"),
                attribute.value(z),
                attribute.required(True),
              ]),
            ]),
            html.input([
              attribute.type_("int"),
              attribute.name("num_exits"),
              attribute.class("hidden"),
              attribute.value(num_exits),
            ]),
          ]),
          html.p([], [
            html.fieldset([], [
              html.legend([], [html.text("Extend Exits?")]),
              html.p([], [
                html.label([], [
                  html.text("Bi-directional? "),
                  html.input([
                    attribute.type_("checkbox"),
                    attribute.id("is_two_way_exit"),
                    attribute.name("is_two_way_exit"),
                    attribute.value("True"),
                    attribute.checked(True),
                  ]),
                ]),
                html.label([], [
                  html.text(" To Room Id "),
                  html.input([
                    attribute.type_("int"),
                    attribute.id("to_room_id"),
                    attribute.name("to_room_id"),
                  ]),
                ]),
                html.label([], [
                  html.text(" Exit Keyword "),
                  html.select(
                    [
                      attribute.id("exit_keyword"),
                      attribute.name("exit_keyword"),
                    ],
                    [
                      html.option([attribute.value("north")], "north"),
                      html.option([attribute.value("south")], "south"),
                      html.option([attribute.value("east")], "east"),
                      html.option([attribute.value("west")], "west"),
                    ],
                  ),
                ]),
                html.label([], [
                  html.text(" Door"),
                  html.input([
                    attribute.type_("checkbox"),
                    attribute.id("door"),
                    attribute.name("is_door"),
                    attribute.value("True"),
                  ]),
                ]),
              ]),
            ]),
            html.input([attribute.type_("submit"), attribute.value("Update")]),
          ]),
        ]),
      ]),
    ])
    |> element.to_document_string()

  wisp.ok()
  |> wisp.html_body(html)
}

fn zone_page(_req: Request, zone: Zone) -> Response {
  let rooms =
    list.map(zone.rooms, fn(room) {
      let room_id = int.to_string(room.room_id)
      html.li([], [
        html.a([attribute.href("/r/" <> room_id)], [
          html.text(room_id <> "-" <> room.name),
        ]),
      ])
    })

  let html =
    html.div([], [html.text("Rooms:"), html.ul([], rooms)])
    |> element.to_string

  wisp.ok()
  |> wisp.html_body(html)
}

fn new_item_page(_req: Request) -> Response {
  let html =
    element.fragment([
      html.head([], [html.style([], css_edit)]),
      html.div([], [
        html.form([attribute.method("post")], [
          html.label([], [
            html.text("Id:"),
            html.input([
              attribute.type_("int"),
              attribute.class("id_readonly"),
              attribute.name("room_id"),
              attribute.readonly(True),
            ]),
          ]),
          html.label([], [
            html.text("Name:"),
            html.input([
              attribute.type_("int"),
              attribute.name("name"),
              attribute.placeholder("Insert Item Name Here"),
              attribute.required(True),
            ]),
          ]),
          html.label([], [
            html.text("Short:"),
            html.input([
              attribute.type_("int"),
              attribute.name("short"),
              attribute.placeholder(
                "Insert what the item shows dropped in the room here",
              ),
              attribute.required(True),
            ]),
          ]),
          html.label([], [
            html.text("Keywords:"),
            html.input([
              attribute.type_("int"),
              attribute.name("keywords"),
              attribute.placeholder(
                "Insert a space separated list of item keywords here.",
              ),
              attribute.required(True),
            ]),
          ]),
          html.div([], [
            html.label([], [html.text("Description:")]),
            html.textarea(
              [
                attribute.name("long"),
                attribute.class("description"),
                attribute.placeholder("Insert item description here."),
                attribute.maxlength(1024),
                attribute.spellcheck(True),
                attribute.required(True),
              ],
              "",
            ),
          ]),
          html.input([attribute.type_("submit"), attribute.value("Update")]),
        ]),
      ]),
    ])
    |> element.to_string

  wisp.ok() |> wisp.html_body(html)
}

fn item_page(_req: Request, item: sql.ItemGetRow) -> Response {
  let html =
    element.fragment([
      html.head([], [html.style([], css_edit)]),
      html.div([], [
        html.form([attribute.method("post")], [
          html.label([], [
            html.text("Id:"),
            html.input([
              attribute.type_("int"),
              attribute.class("id_readonly"),
              attribute.name("item_id"),
              attribute.value(int.to_string(item.item_id)),
              attribute.readonly(True),
            ]),
          ]),
          html.label([], [
            html.text("Name:"),
            html.input([
              attribute.type_("short"),
              attribute.name("short"),
              attribute.value(item.name),
              attribute.required(True),
            ]),
          ]),
        ]),
        html.div([], [
          html.label([], [
            html.text("Short:"),
            html.input([
              attribute.type_("short"),
              attribute.name("short"),
              attribute.value(item.short),
              attribute.required(True),
            ]),
          ]),
          html.label([], [
            html.text("Keywords:"),
            html.input([
              attribute.type_("short"),
              attribute.name("keywords"),
              attribute.value(string.join(item.keywords, " ")),
              attribute.required(True),
            ]),
          ]),
          html.div([], [
            html.label([], [html.text("Description:")]),
            html.textarea(
              [
                attribute.name("long"),
                attribute.class("description"),
                attribute.maxlength(1024),
                attribute.spellcheck(True),
                attribute.required(True),
              ],
              item.long,
            ),
          ]),
          html.input([attribute.type_("submit"), attribute.value("Update")]),
        ]),
      ]),
    ])
    |> element.to_string

  wisp.ok() |> wisp.html_body(html)
}

fn insert_item(req: Request, db: process.Name(pog.Message)) -> Response {
  use formdata <- wisp.require_form(req)
  let result = {
    use item <- try(parse_item(formdata))
    let db = pog.named_connection(db)
    use sql.ItemInsertRow(item_id) <- try(query1(
      sql.item_insert(db, item.name, item.short, item.long, item.keywords),
      "item id",
    ))
    let item_id = int.to_string(item_id)
    let success =
      "<a href='/i/" <> item_id <> "'>Inserted item id #" <> item_id <> "!</a>"
    Ok(success)
  }
  case result {
    Ok(content) -> {
      wisp.ok()
      |> wisp.html_body(content)
    }

    Error(error) -> wisp.bad_request(string.inspect(error))
  }
}

fn update_item(req: Request, db: process.Name(pog.Message)) -> Response {
  use formdata <- wisp.require_form(req)
  let result = {
    use item_id <- try(form_get(formdata, "item_id"))
    use id <- try(
      string_to_int(item_id)
      |> result.replace_error(WrongType("Invalid item id")),
    )
    use item <- try(parse_item(formdata))
    let db = pog.named_connection(db)
    use _ <- try(
      query0(sql.item_update(
        db,
        id,
        item.name,
        item.short,
        item.long,
        item.keywords,
      )),
    )
    let success =
      "<a href='/r/" <> item_id <> "'>Updated item id #" <> item_id <> "!</a>"
    Ok(success)
  }

  case result {
    Ok(content) -> {
      wisp.ok()
      |> wisp.html_body(content)
    }

    Error(error) -> wisp.bad_request(string.inspect(error))
  }
}

fn new_mobile_page(_req: Request) -> Response {
  let html =
    element.fragment([
      html.head([], [html.style([], css_edit)]),
      html.div([], [
        html.form([attribute.method("post")], [
          html.label([], [
            html.text("Id:"),
            html.input([
              attribute.type_("int"),
              attribute.class("id_readonly"),
              attribute.name("room_id"),
              attribute.readonly(True),
            ]),
          ]),
          html.label([], [
            html.text("Name:"),
            html.input([
              attribute.type_("int"),
              attribute.name("name"),
              attribute.placeholder("Insert mobile Name Here"),
              attribute.required(True),
            ]),
          ]),
          html.label([], [
            html.text("Short:"),
            html.input([
              attribute.type_("int"),
              attribute.name("short"),
              attribute.placeholder(
                "Insert what the mobile shows dropped in the room here",
              ),
              attribute.required(True),
            ]),
          ]),
          html.label([], [
            html.text("Keywords:"),
            html.input([
              attribute.type_("int"),
              attribute.name("keywords"),
              attribute.placeholder(
                "Insert a space separated list of mobile keywords here.",
              ),
              attribute.required(True),
            ]),
          ]),
          html.div([], [
            html.label([], [html.text("Description:")]),
            html.textarea(
              [
                attribute.name("long"),
                attribute.class("description"),
                attribute.placeholder("Insert mobile description here."),
                attribute.maxlength(1024),
                attribute.spellcheck(True),
                attribute.required(True),
              ],
              "",
            ),
          ]),
          html.input([attribute.type_("submit"), attribute.value("Update")]),
        ]),
      ]),
    ])
    |> element.to_string

  wisp.ok() |> wisp.html_body(html)
}

fn update_mobile(req: Request, db: process.Name(pog.Message)) -> Response {
  use formdata <- wisp.require_form(req)
  let result = {
    use mobile_id <- try(form_get(formdata, "mobile_id"))
    use id <- try(
      string_to_int(mobile_id)
      |> result.replace_error(WrongType("Invalid mobile id")),
    )
    use mobile <- try(parse_mobile(formdata))
    let db = pog.named_connection(db)
    use _ <- try(
      query0(sql.mobile_update(
        db,
        id,
        mobile.name,
        mobile.short,
        mobile.long,
        mobile.keywords,
      )),
    )
    let success =
      "<a href='/r/"
      <> mobile_id
      <> "'>Updated mobile id #"
      <> mobile_id
      <> "!</a>"
    Ok(success)
  }

  case result {
    Ok(content) -> {
      wisp.ok()
      |> wisp.html_body(content)
    }

    Error(error) -> wisp.bad_request(string.inspect(error))
  }
}

fn insert_mobile(req: Request, db: process.Name(pog.Message)) -> Response {
  use formdata <- wisp.require_form(req)
  let result = {
    use mobile <- try(parse_mobile(formdata))
    let db = pog.named_connection(db)
    use sql.MobileInsertRow(mobile_id) <- try(query1(
      sql.mobile_insert(
        db,
        mobile.name,
        mobile.short,
        mobile.long,
        mobile.keywords,
      ),
      "mobile id",
    ))
    let mobile_id = int.to_string(mobile_id)
    let success =
      "<a href='/r/"
      <> mobile_id
      <> "'>Inserted mobile id #"
      <> mobile_id
      <> "!</a>"
    Ok(success)
  }
  case result {
    Ok(content) -> {
      wisp.ok()
      |> wisp.html_body(content)
    }

    Error(error) -> wisp.bad_request(string.inspect(error))
  }
}

fn insert_room(req: Request, db: process.Name(pog.Message)) -> Response {
  use formdata <- wisp.require_form(req)
  let db = pog.named_connection(db)
  let result = {
    use room <- try(parse_room(formdata))
    use sql.RoomInsertRow(room_id) <- try(query1(
      sql.room_insert(
        db,
        room.zone_id,
        room.name,
        room.desc,
        room.symbol,
        room.x,
        room.y,
        room.z,
      ),
      "Room Id",
    ))
    let room_id = int.to_string(room_id)
    let success =
      "<a href='/r/" <> room_id <> "'>Inserted room id #" <> room_id <> "!</a>"
    Ok(success)
  }

  case result {
    Ok(content) -> {
      wisp.ok()
      |> wisp.html_body(content)
    }

    Error(error) -> wisp.bad_request(string.inspect(error))
  }
}

fn update_room(req: Request, db: process.Name(pog.Message)) -> Response {
  use formdata <- wisp.require_form(req)
  let db = pog.named_connection(db)
  let result = {
    use room_id <- try(form_get(formdata, "room_id"))
    use id <- try(
      string_to_int(room_id)
      |> result.replace_error(WrongType("Invalid room id")),
    )
    use room <- try(parse_room(formdata))
    use to_room_id <- try(case form_get_int(formdata, "to_room_id") {
      Ok(id) if id > 0 -> Ok(id)
      Ok(_) -> Error(NotFound("To Room Id"))
      Error(err) -> Error(err)
    })
    use _ <- try(
      query0(sql.room_update(
        db,
        id,
        room.zone_id,
        room.name,
        room.desc,
        room.symbol,
        room.x,
        room.y,
        room.z,
      )),
    )

    // Delete any exits
    list.key_filter(formdata.values, "delete_exit_id")
    |> list.filter_map(string_to_int)
    |> list.each(fn(id) { query0(sql.exit_deactivate(db, id)) })

    let success = "<a href='/r/" <> room_id <> "'>Updated!</a>"
    // Add exit if inputted
    use exit_keyword <- try(
      form_get(formdata, "exit_keyword") |> result.map(string_to_direction),
    )
    let door = case form_get_bool(formdata, "door") {
      True -> Some(DoorInsert("closed"))
      False -> None
    }
    use _ <- try(new_exit(db, ExitInsert(id, to_room_id, exit_keyword:, door:)))
    use <- bool.guard(!form_get_bool(formdata, "is_two_way_exit"), Ok(success))
    // If the exit is two-way, insert other side
    use _ <- result.try(new_exit(
      db,
      ExitInsert(
        to_room_id,
        id,
        exit_keyword: direction_opposite(exit_keyword),
        door:,
      ),
    ))
    Ok(success)
  }

  case result {
    Ok(content) -> {
      wisp.ok()
      |> wisp.html_body(content)
    }

    Error(error) -> wisp.bad_request(string.inspect(error))
  }
}

fn parse_item(formdata: wisp.FormData) -> Result(ItemParsed, Error) {
  use name <- try(form_get(formdata, "name"))
  use short <- try(form_get(formdata, "short"))
  use long <- try(form_get(formdata, "long"))
  use keywords <- try(form_get(formdata, "keywords"))
  let keywords =
    keywords
    |> string.trim
    |> string.split(" ")
    |> list.filter(fn(kw) { kw != "" })

  use keywords <- try(case keywords {
    keywords if keywords != [] -> Ok(keywords)
    _ -> Error(NotFound("Keywords"))
  })
  Ok(ItemParsed(name:, short:, long:, keywords:))
}

fn parse_mobile(formdata: wisp.FormData) -> Result(MobileParsed, Error) {
  use _zone_id <- try(form_get_int(formdata, "zone_id"))
  use name <- try(form_get(formdata, "name"))
  use short <- try(form_get(formdata, "short"))
  use long <- try(form_get(formdata, "long"))
  use keywords <- try(form_get(formdata, "keywords"))
  use keywords <- try(case string.split(keywords, " ") {
    keywords if keywords != [] -> Ok(keywords)
    _ -> Error(NotFound("Keywords"))
  })
  Ok(MobileParsed(name:, short:, long:, keywords:))
}

fn parse_room(formdata: wisp.FormData) -> Result(RoomParsed, Error) {
  use zone_id <- try(form_get_int(formdata, "zone_id"))
  use name <- try(form_get(formdata, "name"))
  use desc <- try(form_get(formdata, "description"))
  use symbol <- try(form_get(formdata, "symbol"))
  use x <- try(form_get_int(formdata, "x"))
  use y <- try(form_get_int(formdata, "y"))
  use z <- try(form_get_int(formdata, "z"))
  Ok(RoomParsed(zone_id:, name:, desc:, symbol:, x:, y:, z:))
}

fn direction_to_string(direction: Direction) -> String {
  case direction {
    North -> "north"
    South -> "south"
    East -> "east"
    West -> "west"
  }
}

fn string_to_direction(string: String) -> Direction {
  case string {
    "north" -> North
    "south" -> South
    "east" -> East
    "west" -> West
    _ -> North
  }
}

fn direction_opposite(keyword: Direction) -> Direction {
  case keyword {
    North -> South
    South -> North
    East -> West
    West -> East
  }
}

fn string_to_int(s: String) -> Result(Int, Nil) {
  case bit_array.from_string(s) {
    <<"-", rest:bits>> ->
      string_to_int_loop(rest, 0)
      |> result.map(fn(x) { -x })

    s -> string_to_int_loop(s, 0)
  }
}

fn string_to_int_loop(s: BitArray, acc: Int) -> Result(Int, Nil) {
  case s {
    <<>> -> Ok(acc)
    <<"-", rest:bits>> -> string_to_int_loop(rest, -acc)
    <<x:size(8), rest:bits>> if x >= char_0 && x <= char_9 ->
      string_to_int_loop(rest, acc * 10 + { x - char_0 })
    _ -> Error(Nil)
  }
}

fn new_exit(db: pog.Connection, data: ExitInsert) -> Result(Nil, Error) {
  let ExitInsert(from_room_id:, to_room_id:, exit_keyword:, door:) = data
  let exit_keyword = direction_to_string(exit_keyword)
  case door {
    Some(_door_data) -> {
      use sql.DoorInsertRow(door_id) <- try(query1(
        sql.door_insert(db, sql.Closed),
        "door_id",
      ))
      use _ <- try(
        query0(sql.exit_insert_w_door(
          db,
          from_room_id,
          to_room_id,
          exit_keyword,
          door_id,
        )),
      )
      Ok(Nil)
    }

    None -> {
      use _ <- try(
        query0(sql.exit_insert(db, from_room_id, to_room_id, exit_keyword)),
      )
      Ok(Nil)
    }
  }
}

fn form_get(formdata: wisp.FormData, key: String) -> Result(String, Error) {
  list.key_find(formdata.values, key)
  |> result.replace_error(FormDataMissing(key))
}

fn form_get_int(formdata: wisp.FormData, key: String) -> Result(Int, Error) {
  use int <- try(
    list.key_find(formdata.values, key)
    |> result.replace_error(FormDataMissing(key)),
  )
  use int <- try(
    string_to_int(int) |> result.replace_error(WrongType("Invalid " <> key)),
  )
  Ok(int)
}

fn form_get_bool(formdata: wisp.FormData, key: String) -> Bool {
  list.key_find(formdata.values, key) == Ok("True")
}

fn query0(
  result: Result(pog.Returned(a), pog.QueryError),
) -> Result(Nil, Error) {
  use returned <- result.try(result.map_error(result, Database))
  case returned {
    pog.Returned(count: 1, rows: []) -> Ok(Nil)
    _ ->
      Error(NotFound(
        "query0() called but >0 returned. Did you mean query1() or query_many()?",
      ))
  }
}

fn query1(
  result: Result(pog.Returned(a), pog.QueryError),
  expected expected: String,
) -> Result(a, Error) {
  use returned <- try(result.map_error(result, Database))
  case returned {
    pog.Returned(count: 1, rows: [returned]) -> Ok(returned)
    _ -> Error(NotFound(expected))
  }
}

fn query_many(
  result: Result(pog.Returned(a), pog.QueryError),
) -> Result(List(a), Error) {
  use pog.Returned(rows:, ..) <- try(result.map_error(result, Database))
  Ok(rows)
}

fn transaction(
  db: process.Name(pog.Message),
  callback: fn(pog.Connection) -> Result(a, Error),
) -> Result(a, Error) {
  let db = pog.named_connection(db)
  pog.transaction(db, callback)
  |> result.map_error(fn(err) {
    case err {
      pog.TransactionQueryError(err) -> Database(err)
      pog.TransactionRolledBack(err) -> err
    }
  })
}
