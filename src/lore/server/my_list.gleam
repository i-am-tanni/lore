//// An assortment of extra list functions.
////

import gleam/bool
import gleam/dict.{type Dict}
import gleam/int
import gleam/list.{Continue, Stop}
import gleam/option.{type Option, None, Some}
import gleam/pair
import gleam/result

/// Returns the nth match in the list.
/// Like the `gleam/list` function `find`, but allows you to elect a match
/// other than the first.
/// If a negative ordinal is provided, the match is found in reverse order.
///
/// ## Example
///
/// ```gleam
/// type Person{
///   Teacher(name: String)
///   Student(name: String)
/// }
///
/// [Teacher("Sue"), Student("Bob"), Teacher("Beth")]
/// |> find_nth(2, fn(x){
///   case x {
///     Teacher(..) -> True
///     _ -> False
///   }
/// })
/// // -> Ok(Teacher(name: "Beth"))
/// ```
///
pub fn find_nth(
  in list: List(a),
  nth ordinal: Int,
  one_that is_desired: fn(a) -> Bool,
) -> Result(a, Nil) {
  case ordinal > 0 {
    True -> find_nth_loop(list, ordinal, is_desired)
    // If order is negative, reverse the list and seek bottom to top
    False -> find_nth_loop(list.reverse(list), -ordinal, is_desired)
  }
}

fn find_nth_loop(
  in list: List(a),
  nth ordinal: Int,
  one_that is_desired: fn(a) -> Bool,
) -> Result(a, Nil) {
  case list {
    [] -> Error(Nil)
    [x, ..rest] ->
      case is_desired(x) {
        True if ordinal <= 1 -> Ok(x)
        True -> find_nth_loop(in: rest, nth: ordinal - 1, one_that: is_desired)
        False -> find_nth_loop(in: rest, nth: ordinal, one_that: is_desired)
      }
  }
}

pub fn filter_take(
  in list: List(a),
  up_to num_elements: Int,
  one_that is_desired: fn(a) -> Bool,
) -> List(a) {
  filter_take_loop(list, num_elements, is_desired, [])
}

pub fn filter_take_loop(
  list: List(a),
  count: Int,
  predicate: fn(a) -> Bool,
  acc: List(a),
) -> List(a) {
  case list {
    [] -> list.reverse(acc)
    _ if count < 1 -> list.reverse(acc)
    [first, ..rest] ->
      case predicate(first) {
        True -> filter_take_loop(rest, count - 1, predicate, [first, ..acc])
        False -> filter_take_loop(rest, count, predicate, acc)
      }
  }
}

/// Returns the result of a find that matches the most keywords.
///
pub fn find_with_most_keywords(
  in list: List(a),
  with keywords: List(String),
  that_satisfies match_fun: fn(a, String) -> Bool,
) -> Result(a, Nil) {
  let perfect_score = list.length(keywords)

  // this is basically a list.max_until() that early returns on a perfect score
  list.fold_until(list, #(0, Error(Nil)), fn(acc, x) {
    let score = list.count(keywords, match_fun(x, _))
    // early return on a perfect score
    use <- bool.lazy_guard(score == perfect_score, fn() {
      Stop(#(perfect_score, Ok(x)))
    })
    // else...
    case score > pair.first(acc) {
      // ...if a better match is found, add to the accumulator
      True -> Continue(#(score, Ok(x)))
      // ...or keep seeking a better match
      False -> Continue(acc)
    }
  })
  |> pair.second
}

/// Choose a random member of the list.
///
pub fn random(list: List(a)) -> Result(a, Nil) {
  list.shuffle(list)
  |> list.first
}

/// Get member at the given index
///
pub fn at(list: List(a), index: Int) -> Result(a, Nil) {
  case list {
    [] -> Error(Nil)
    [first, ..] if index < 1 -> Ok(first)
    [_, ..rest] -> at(rest, index - 1)
  }
}

/// Groups items in the list.
/// Similar to `list.group`, but the values are mapped.
/// Warning! The lists are reversed.
///
pub fn group_by(
  list: List(a),
  group_fun: fn(a) -> #(k, v),
) -> Dict(k, List(v)) {
  list.fold(list, dict.new(), fn(acc, x) {
    let #(key, val) = group_fun(x)
    case dict.get(acc, key) {
      Ok(list) -> dict.insert(acc, key, [val, ..list])
      Error(Nil) -> dict.insert(acc, key, [val])
    }
  })
}

/// Insert element into list when compare_fun returns `True`
///
pub fn insert_when(
  list: List(a),
  element: a,
  compare_fun: fn(a, a) -> Bool,
) -> List(a) {
  insert_when_loop(list, element, compare_fun, [])
}

fn insert_when_loop(
  list: List(a),
  element: a,
  compare_fun: fn(a, a) -> Bool,
  acc: List(a),
) -> List(a) {
  case list {
    [] -> list.reverse([element, ..acc])
    [first, ..rest] ->
      case compare_fun(first, element) {
        True -> [element, ..acc] |> list.reverse |> list.append(list)
        False -> insert_when_loop(rest, element, compare_fun, [first, ..acc])
      }
  }
}

/// Like list.unique(), but includes a function for generating a key
/// Warning! This does NOT preserve list order
///
pub fn unique_by(list: List(a), key_fun: fn(a) -> b) -> List(a) {
  unique_by_loop(list, dict.new(), [], key_fun)
}

fn unique_by_loop(
  list: List(a),
  seen: Dict(b, Nil),
  acc: List(a),
  key_fun: fn(a) -> b,
) -> List(a) {
  case list {
    [] -> acc
    [first, ..rest] -> {
      let key = key_fun(first)
      case dict.has_key(seen, key) {
        True -> unique_by_loop(rest, seen, acc, key_fun)
        False ->
          unique_by_loop(
            rest,
            dict.insert(seen, key, Nil),
            [first, ..acc],
            key_fun,
          )
      }
    }
  }
}

/// Similar to list.key_pop but with a function for the filter instead of a key
/// A negative ordinal searches in reverse order.
/// An error is returned if nothing is found or the list is empty.
///
pub fn pop_nth_match(
  list: List(a),
  ordinal: Int,
  is_match: fn(a) -> Bool,
) -> Result(#(a, List(a)), Nil) {
  case ordinal > 0 {
    True -> pop_nth_match_loop(list, ordinal, is_match, [])
    False ->
      pop_nth_match_loop(list.reverse(list), ordinal * -1, is_match, [])
      |> result.map(fn(tuple) {
        let #(item, filtered) = tuple
        #(item, list.reverse(filtered))
      })
  }
}

fn pop_nth_match_loop(
  list: List(a),
  ordinal: Int,
  is_match: fn(a) -> Bool,
  checked: List(a),
) -> Result(#(a, List(a)), Nil) {
  case list {
    [] -> Error(Nil)
    [first, ..rest] ->
      case is_match(first) {
        True if ordinal <= 1 -> Ok(#(first, reverse_and_prepend(checked, rest)))
        True ->
          pop_nth_match_loop(rest, ordinal - 1, is_match, [first, ..checked])
        False -> pop_nth_match_loop(rest, ordinal, is_match, [first, ..checked])
      }
  }
}

fn reverse_and_prepend(list prefix: List(a), to suffix: List(a)) -> List(a) {
  case prefix {
    [] -> suffix
    [first, ..rest] -> reverse_and_prepend(list: rest, to: [first, ..suffix])
  }
}

/// Similar to list.map() but only performs the map if the callback returns
/// Ok(update). On Error(_), does NOT update.
///
pub fn update(list: List(a), update_fun: fn(a) -> Result(a, b)) -> List(a) {
  update_loop(list, update_fun, [])
}

fn update_loop(
  list: List(a),
  update_fun: fn(a) -> Result(a, b),
  acc: List(a),
) -> List(a) {
  case list {
    [] -> list.reverse(acc)
    [first, ..rest] ->
      case update_fun(first) {
        Ok(update) -> update_loop(rest, update_fun, [update, ..acc])
        Error(_) -> update_loop(rest, update_fun, [first, ..acc])
      }
  }
}

/// Like list.map, but maps over a range instead
///
pub fn map_range(start: Int, stop: Int, map_fun: fn(Int) -> a) -> List(a) {
  int.range(start, stop, [], fn(acc, i) { [map_fun(i), ..acc] })
  |> list.reverse
}

// A combination of list.partition and list.take where the partition short
// circuits once the desired amount is categorized into the first list
// Returns #(matches, remainder)
pub fn partition_take(
  list: List(a),
  up_to_n: Int,
  is_match: fn(a) -> Bool,
) -> #(List(a), List(a)) {
  case up_to_n {
    _ if up_to_n > 0 -> partition_take_loop(list, up_to_n, is_match, [], [])
    _ if up_to_n < 0 ->
      partition_take_loop(list.reverse(list), -1 * up_to_n, is_match, [], [])
    _ -> #([], list)
  }
}

fn partition_take_loop(
  list: List(a),
  up_to_n: Int,
  is_match: fn(a) -> Bool,
  matches: List(a),
  remaining: List(a),
) -> #(List(a), List(a)) {
  case list {
    [] -> #(list.reverse(matches), list.reverse(remaining))
    rest if up_to_n < 1 -> #(
      list.reverse(matches),
      list.reverse(remaining) |> list.append(rest),
    )
    [first, ..rest] ->
      case is_match(first) {
        True ->
          partition_take_loop(
            rest,
            up_to_n - 1,
            is_match,
            [first, ..matches],
            remaining,
          )
        False ->
          partition_take_loop(rest, up_to_n, is_match, matches, [
            first,
            ..remaining
          ])
      }
  }
}

// If found returns the first match in the list and the list with all matches
// rejected. If not found, returns an error.
// WARNING! All matches are removed!
//
pub fn find_reject(
  list: List(a),
  fun: fn(a) -> Bool,
) -> Result(#(a, List(a)), Nil) {
  find_reject_loop(list, fun, None, [])
}

pub fn find_reject_loop(
  list: List(a),
  fun: fn(a) -> Bool,
  found: Option(a),
  acc: List(a),
) -> Result(#(a, List(a)), Nil) {
  case list, found {
    [], None -> Error(Nil)
    [], Some(found) -> Ok(#(found, list.reverse(acc)))
    [first, ..rest], _ ->
      case fun(first) {
        True if found == None -> find_reject_loop(rest, fun, Some(first), acc)
        True -> find_reject_loop(rest, fun, found, acc)
        False -> find_reject_loop(rest, fun, found, [first, ..acc])
      }
  }
}
