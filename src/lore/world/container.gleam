//// Track internal state of containers
////

import gleam/dict.{type Dict}
import gleam/erlang/process
import gleam/list
import gleam/otp/actor
import gleam/result
import logging
import lore/world.{type Id, type ItemInstance}
import lore/world/keyword
import pog

pub type Message {
  PutIn(container_id: Id(ItemInstance), item: ItemInstance)
  PutInMany(container_id: Id(ItemInstance), items: List(ItemInstance))
  GetOut(
    caller: process.Subject(Result(ItemInstance, Nil)),
    container_id: Id(ItemInstance),
    search: keyword.OrdinalSearch,
  )
  GetOutAll(
    caller: process.Subject(Result(List(ItemInstance), Nil)),
    container_id: Id(ItemInstance),
  )
  GetOutMany(
    caller: process.Subject(Result(List(ItemInstance), Nil)),
    container_id: Id(ItemInstance),
    search: keyword.QuantitySearch,
  )
  Contents(
    caller: process.Subject(Result(List(ItemInstance), Nil)),
    container_id: Id(ItemInstance),
  )
  Upsert(container_id: Id(ItemInstance), contents: List(ItemInstance))
  Delete(container_id: Id(ItemInstance))
}

type State {
  State(data: Dict(Id(ItemInstance), List(ItemInstance)))
}

pub fn start(
  table_name: process.Name(Message),
  db: process.Name(pog.Message),
) -> Result(actor.Started(process.Subject(Message)), actor.StartError) {
  logging.log(logging.Info, "Starting Container table")

  actor.new_with_initialiser(500, fn(self) { init(self, table_name, db) })
  |> actor.named(table_name)
  |> actor.on_message(recv)
  |> actor.start
}

fn init(
  self: process.Subject(Message),
  _table_name: process.Name(Message),
  _db: process.Name(pog.Message),
) -> Result(actor.Initialised(State, Message, process.Subject(Message)), String) {
  State(data: dict.new())
  |> actor.initialised
  |> actor.returning(self)
  |> Ok
}

/// Put items in the container
/// TODO: receive container as a parameter and confirm it is a valid container before
/// sending to actor
///
pub fn put(
  actor_name: process.Name(Message),
  container_id: Id(ItemInstance),
  items: List(ItemInstance),
) {
  let process = process.named_subject(actor_name)
  case items {
    [item] -> actor.send(process, PutIn(container_id, item))
    [] -> Nil
    items -> actor.send(process, PutInMany(container_id, items))
  }
}

pub fn get(
  actor_name: process.Name(Message),
  container_id: Id(ItemInstance),
  search: keyword.Search,
) -> List(ItemInstance) {
  let subject = process.named_subject(actor_name)
  case search {
    keyword.Ordinal(search) ->
      actor.call(subject, 500, GetOut(_, container_id, search))
      |> result.map(list.wrap)
      |> result.unwrap([])

    keyword.Quantity(search) ->
      actor.call(subject, 500, GetOutMany(_, container_id, search))
      |> result.unwrap([])
  }
}

pub fn get1(
  actor_name: process.Name(Message),
  container_id: Id(ItemInstance),
  search: keyword.OrdinalSearch,
) -> Result(ItemInstance, Nil) {
  process.named_subject(actor_name)
  |> actor.call(500, GetOut(_, container_id, search))
}

pub fn get_all(
  actor_name: process.Name(Message),
  container_id: Id(ItemInstance),
) -> Result(List(ItemInstance), Nil) {
  process.named_subject(actor_name)
  |> actor.call(500, GetOutAll(_, container_id:))
}

pub fn get_many(
  actor_name: process.Name(Message),
  container_id: Id(ItemInstance),
  search: keyword.QuantitySearch,
) -> Result(List(ItemInstance), Nil) {
  process.named_subject(actor_name)
  |> actor.call(500, GetOutMany(_, container_id, search))
}

pub fn upsert(
  actor_name: process.Name(Message),
  container_id: Id(ItemInstance),
  items: List(ItemInstance),
) {
  process.named_subject(actor_name)
  |> actor.send(Upsert(container_id, items))
}

pub fn delete(
  actor_name: process.Name(Message),
  container_id: Id(ItemInstance),
) {
  process.named_subject(actor_name)
  |> actor.send(Delete(container_id))
}

pub fn contents(
  actor_name: process.Name(Message),
  container_id: Id(ItemInstance),
) -> Result(List(ItemInstance), Nil) {
  process.named_subject(actor_name)
  |> actor.call(500, Contents(_, container_id))
}

fn recv(state: State, msg: Message) -> actor.Next(State, Message) {
  let state = case msg {
    PutIn(container_id:, item:) -> {
      case dict.get(state.data, container_id) {
        Ok(contents) ->
          State(data: dict.insert(state.data, container_id, [item, ..contents]))
        Error(_) -> state
      }
    }

    PutInMany(container_id:, items:) -> {
      case dict.get(state.data, container_id) {
        Ok(contents) ->
          State(data: dict.insert(
            state.data,
            container_id,
            list.append(items, contents),
          ))
        Error(_) -> state
      }
    }

    GetOut(caller:, container_id:, search:) -> {
      let contents = dict.get(state.data, container_id) |> result.unwrap([])
      let result = keyword.pop_nth_match(contents, search, world.item_matches)
      case result {
        Ok(#(item, updated)) -> {
          let id = item.id
          list.filter(contents, fn(instance) { instance.id != id })
          actor.send(caller, Ok(item))
          State(data: dict.insert(state.data, container_id, updated))
        }
        Error(_) -> state
      }
    }

    GetOutMany(caller:, container_id:, search:) -> {
      let contents = dict.get(state.data, container_id) |> result.unwrap([])
      let #(matches, updated) =
        keyword.partition_take(contents, search, world.item_matches)
      case matches != [] {
        True -> {
          actor.send(caller, Ok(matches))
          State(data: dict.insert(state.data, container_id, updated))
        }
        False -> {
          actor.send(caller, Error(Nil))
          state
        }
      }
    }

    GetOutAll(caller:, container_id:) -> {
      case dict.get(state.data, container_id) {
        Ok(contents) -> {
          actor.send(caller, Ok(contents))
          State(data: dict.insert(state.data, container_id, []))
        }
        Error(_) -> {
          actor.send(caller, Error(Nil))
          state
        }
      }
    }

    Contents(caller:, container_id:) -> {
      case dict.get(state.data, container_id) {
        Ok(contents) -> {
          actor.send(caller, Ok(contents))
          state
        }
        Error(_) -> {
          actor.send(caller, Error(Nil))
          state
        }
      }
    }

    Upsert(container_id:, contents:) ->
      State(data: dict.insert(state.data, container_id, contents))

    Delete(container_id:) -> State(data: dict.delete(state.data, container_id))
  }

  actor.continue(state)
}
