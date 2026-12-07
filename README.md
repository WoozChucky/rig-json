# rig-json

A JSON library for [Rig](https://github.com/WoozChucky/rig): it reads JSON text (RFC 8259) into a tree of values, and writes a tree back as text, compact or pretty. It is one Rig module, `json`, written in Rig over Basic and [utf8](https://github.com/WoozChucky/rig-utf8), which it imports, with Testing for its own tests, and nothing else.

It needs **Rig 0.6.0**, which brings module scopes, libraries, and `#test` with the Testing module, which its unit tests are written with. Until 0.6.0 is released, it needs Rig built from `main`, at commit `e22bb2ec` or later, the first with `#test`.

## Using it

A program adds it with `rig get https://github.com/WoozChucky/rig-json@TAG`, which brings utf8 along as json's dependency, and imports it with `#import "json";`:

```text
$ rig get https://github.com/WoozChucky/rig-json@v0.1.0
added json v0.1.0
added utf8 v0.1.0 via json
```

utf8 is json's, not the program's: a program that imports it itself adds it with its own `rig get https://github.com/WoozChucky/rig-utf8@v0.1.0`.

```rig
#import "Basic";
#import "json";

main :: () {
    text := "{\"name\": \"rig-json\", \"tags\": [\"json\", \"rig\"], \"stars\": 5}";
    value, error := json_parse(text);
    if error.message.count > 0 {
        print("{}:{}: {}\n", error.line, error.column, error.message);
        free(error.message.data);
        return;
    }
    defer json_free(*value);

    name := json_get(value, "name");
    if name != null {
        if name.* == {
            case .text; print("name: {}\n", it);
            case;       print("name isn't a text\n");
        }
    }
    tags := json_get(value, "tags");
    for 0..json_count(tags.*) - 1 {
        tag := json_at(tags.*, it);
        if tag.* == { case .text; print("tag: {}\n", it); case; }
    }

    json_set(*value, "stars", .{number = 6});
    json_append(tags, json_text("library"));
    written := json_write(value, true);
    print("{}\n", written);
    free(written.data);
}
```

It prints:

```text
name: rig-json
tag: json
tag: rig
{
  "name": "rig-json",
  "tags": [
    "json",
    "rig",
    "library"
  ],
  "stars": 6
}
```

## The API

These are the module's public names; everything else is `#scope_module`, its own.

### Types

```rig
Json_Value :: union #tagged {
    none: void;              // JSON's null (null is Rig's keyword)
    boolean: bool;
    number: float64;
    text: string;
    array: [..]Json_Value;
    object: Json_Object;
}
Json_Member :: struct { name: string; value: Json_Value; }
Json_Object :: struct { members: [..]Json_Member; index: Table(string, int); }
Json_Error  :: struct { message: string; line: int; column: int; }
JSON_MAX_DEPTH :: 512;
```

- `Json_Value`: a value. A zeroed one is `none`. A value is read in a switch, `if value == { case .number; ... it ... }`, and tested with `value == .text`. Numbers, booleans and `none` are written as literals: `.{number = 2}`, `.{boolean = true}`, `.none`.
- `Json_Object`: an object's members, in order, and an index from each name to its position in `members`. A program may go over `members` itself; it changes an object through `json_set`, which keeps the two in step.
- `Json_Error`: what went wrong and where. An empty `message` is no error; `line` and `column` count from 1.
- `JSON_MAX_DEPTH`: how deep arrays and objects may nest in text `json_parse` reads.

### Procedures

- `json_parse :: (text: string) -> Json_Value, Json_Error`: reads `text`, one JSON value with white space around it, into a value. On an error it gives `none` and the error, having freed what it made.
- `json_write :: (value: Json_Value, pretty: bool = false) -> string`: `value` as JSON text, which the caller frees with `free(text.data)`. Compact unless `pretty`: then each element and member is on a line of its own, indented by two spaces a level, with a space after each `:`. No line feed ends it.
- `json_get :: (value: Json_Value, name: string) -> *Json_Value`: the member `name` of an object; null when `value` isn't an object or has no such member.
- `json_at :: (value: Json_Value, index: int) -> *Json_Value`: element `index` of an array, from 0; null when `value` isn't an array or the index is outside it.
- `json_count :: (value: Json_Value) -> int`: an array's elements or an object's members; 0 for any other value.
- `json_free :: (value: *Json_Value)`: gives back everything `value` holds, at any depth, and leaves it `none`. A null pointer is fine, and so is freeing twice.
- `json_text :: (s: string) -> Json_Value`: a text holding a copy of `s`.
- `json_array :: () -> Json_Value`, `json_object :: () -> Json_Value`: an empty array, an empty object.
- `json_set :: (object: *Json_Value, name: string, value: Json_Value) -> *Json_Value`: sets the member `name` to `value`, which the object then owns, and gives the member's value. A new name is copied and goes last; a name already there keeps its place, and its old value is freed. Null, taking nothing, when `object` is null or isn't an object.
- `json_append :: (array: *Json_Value, value: Json_Value) -> *Json_Value`: adds `value`, which the array then owns, as the last element, and gives it. Null, taking nothing, when `array` is null or isn't an array.

The pointers `json_get`, `json_at`, `json_set` and `json_append` give are places in the tree, valid until the array or object holding them next changes: a set or an append may move its elements. Writing through one changes the tree; free the old value first (`json_free(p); p.* = json_text("new");`).

A value given to `json_set` or `json_append` must be one the tree doesn't hold already, whole or in part, and must be given once: a copy of a value shares its memory, so the tree would free it twice. `json_set` frees the member's old value first, so after `json_set(*root, "a", json_get(root, "a").*)` the tree holds memory already freed, which writing reads and `json_free` frees again; so does replacing a member with a value inside it. To move a value within a tree, take it out first, leaving `none` in its place:

```rig
inner := json_get(config, "inner");
moved := inner.*;
inner.* = .none;              // the tree no longer holds it
json_set(*config, "settings", moved);
```

## How it behaves

- **Objects** keep their members in order: writing a parsed object back keeps the order of the text. Names are found through a `Table(string, int)`. A name given twice in a text keeps the **last** value, in the place of the first, as `json_set` does: `{"a":1,"b":2,"a":3}` reads as `{"a":3,"b":2}`.
- **Strings** are UTF-8. Every JSON escape is read: `\" \\ \/ \b \f \n \r \t` and `\uXXXX`, a surrogate pair becoming the one character it stands for. Invalid UTF-8, a lone surrogate, an unknown escape and a control character (below 0x20) written as it is are errors. `\u0000` is read as a zero byte. When writing, `"` and `\` are escaped, the control characters as `\b \f \n \r \t` or `\u00XX`, and the rest written as it is; a byte that isn't part of well-formed UTF-8 is written as `\ufffd`, so the text is always valid JSON.
- **Numbers** are `float64`, read as RFC 8259's grammar has them (no leading zeros, `+`, `.5`, `1.`, NaN or Infinity) and rounded to the nearest `float64` by C's `strtod`. Text is always read and written with JSON's `.`, whatever decimal point a program's C locale (`setlocale`) gives `strtod` and `snprintf`. A number too large for a `float64` is an error; one too small is zero. Written, an integer below 2^53 is its digits, `-0` keeps its sign, and any other number is the shortest of C's `%.1g` to `%.17g` that reads back as the same `float64`, its exponent without `+` or leading zeros (`1e21`, `2.5e-7`). NaN and the infinities, which JSON has no text for, are written as `null`.
- **Errors** are one sentence each, as Rig's own are, with the line and column, counted from 1. A line ends at a line feed; a column counts bytes. For example: `expected ',' or ']' after an array's element, found '}'`, `expected a value, found 'NaN'`, `a number can't have a leading zero, as in 012`, `lone surrogate '\ud800'; a high surrogate must be followed by a low one, as in \ud83d\ude00`, `invalid UTF-8 at byte 0xff`, `unterminated string`. `tests/errors.rig` has every one.
- **Nesting** deeper than `JSON_MAX_DEPTH` (512) arrays and objects is an error, `arrays and objects nest more than 512 deep here`. `json_parse`, `json_write` and `json_free` walk a tree with loops and a stack of their own, not by recursion, so no text, and no tree built by hand, can run a program out of stack.
- **White space** is JSON's four bytes. A UTF-8 byte-order mark at the start of the text is skipped, and line 1's columns are counted after it.
- **Memory:** everything is allocated with `context.allocator`, at the call that makes it: a parsed tree, a text from `json_text`, a name `json_set` copies, the text `json_write` gives and an error's message. So a tree is freed with the allocator that was in the context when it was made, and memory from an arena or a pool works too. Make, change and free a tree with one allocator in the context: `json_free` gives texts and names back to the context's allocator, and arrays and objects to the allocator each took when it first grew, so a tree whose parts come from two allocators can't be freed whole. `json_free` gives a whole tree back; `free(text.data)` gives back what `json_write` gave, and `free(error.message.data)` an error's message. A value given to `json_set` or `json_append` belongs to the tree from then on: its text must be `context.allocator`'s, as `json_text` makes it, not a literal.
- **While compiling**, in a `#run`, everything works as at run time, numbers under a C locale whose decimal point is `,` too: json asks `snprintf` for the decimal point, so it is that of the C library whose `snprintf` and `strtod` it calls, which in a `#run` on Windows is the compiler's own, not the `ucrtbase.dll` whose `setlocale` a `#run` calls (Rig's spec, 10.8). A `#run`'s result can't hold a resizable array, so it gives back what it needs of a tree (a count, a number, a text) rather than the tree.

## Testing

The module has two kinds of tests.

**Unit tests** are the `#test` procedures of `src/tests.rig`, part of the module, so they reach what is `#scope_module` too: the parser's and the writer's own procedures (`parse_string`, `parse_number`, `line_and_column`, `write_string`, `write_number` and the rest), each tested alone, beside the public ones. They use Testing's checks and run under its memory debugger. `rig build` checks them and leaves them out of a program; `rig test` runs them, from the repository's root, once `rig fetch` has put utf8 in the cache:

```sh
rig test .                        # all of them
rig test . parse                  # those whose name contains "parse"
```

It builds `.build/json-test`, runs it, and prints a line a test, `json.test_word_at ... PASS (6 checks)`, a failure's place under its test, and the counts; its exit status is 1 when a test fails.

**Test programs** check the module from outside, as a program that imports it sees it, and hold what is too long for a unit test. Each program in `tests/` is a Rig program that imports `json` (the repository's `rig.lock` says `module json`, so the tests find the module at the root), runs its checks with Basic's memory debugger as the context's allocator, prints each failure and a line of counts, and exits with status 1 when a check fails or memory isn't freed.

- `parse.rig`: what each kind of value reads as, white space, order, duplicate names, the lookups, nesting to the limit;
- `errors.rig`: every error message, at its line and column;
- `write.rig`: compact and pretty text, numbers, escapes, and building trees with `json_set` and `json_append`;
- `suite.rig`: accept and reject cases in the manner of JSONTestSuite's `y_` and `n_` files, and the parser's choices for its `i_` ones;
- `memory.rig`: every prefix of a document, and every byte changed, parsed with nothing left; the context's allocator, an arena; trees 100000 deep, built by hand, written and freed;
- `locale.rig`: numbers under a C locale whose decimal point is `,`, at run time and in a `#run` (Windows' `de-DE`, Linux's `de_DE.UTF-8`, which CI generates; skipped where there is none, unless `JSON_TEST_LOCALE` is set, as CI sets it);
- `compile_time.rig`: json in `#run`s.

To run the unit tests, then build and run every test program, from anywhere:

```sh
tests/run.sh                      # Linux; RIG=path/to/rig tests/run.sh for another rig
```

```powershell
pwsh tests/run.ps1                # Windows; -Rig path\to\rig.exe for another rig
```

The test programs are built into `build/tests/`, from the repository's root. Each script first runs `rig fetch`, which puts utf8, the line of `rig.lock` after `module json`, in Rig's cache: over HTTPS the first time, and without the network once it is there.

## Continuous integration

`.github/workflows/ci.yml` runs the tests, `tests/run.sh`, on Linux only, to keep the Actions minutes down; Windows is tested locally, with `tests/run.ps1`, before each push. Until Rig 0.6.0 is released, CI builds Rig from its repository at the commit `RIG_COMMIT` names (with Rig's own `scripts/get_llvm.sh` and `build.sh release`), caching LLVM and the built compiler. Once a release is out, the steps from "Check Rig out" to "Build Rig" can be replaced by a download of the release's archive, `rig-linux-x64.tar.gz`, and its unpacking, with `RIG` naming the `rig` it holds.

## Licence

MIT: see [LICENSE](LICENSE).
