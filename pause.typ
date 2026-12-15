// Subslides: `pause`, `uncover` and `only`.
//
// Typst cannot freeze content yet, so a slide is repeated once per subslide,
// each time hiding what should not be visible yet. Everything is decided when
// the content is built, never during layout, such that the layout of a
// subslide cannot depend on the other ones.
//
//  1. Markers. The three functions only leave a marker in the content.
//  2. Stream. The document is flattened into a stream of elements, each with
//     the stack of styles (set and show rules) that applies to it. This is
//     needed because a set rule nests all that follows it, including the next
//     slides, in a single element. The stream is nested back at the end.
//  3. Subslide. The elements of a slide are transformed for a given subslide:
//     markers are removed, hidden elements are wrapped in `hide` and elements
//     with markers inside are rebuilt from their fields. Partially hidden
//     lists are split into several lists, otherwise the markers of their
//     hidden items would remain visible.
//  4. Slides. The stream is cut into slides, and each slide with markers is
//     replaced by its subslides. When a slide overflows, its pages are found
//     by measuring and a subslide is only made of the pages that it changes.

// -----------------------------------------------------------------------------
// 1. Markers
// -----------------------------------------------------------------------------

#let marker(kind, ..fields) = metadata((slydst: kind, ..fields.named()))

#let pause() = marker("pause")
#let uncover(when, body) = marker("uncover", when: when, body: body)
#let only(when, body) = marker("only", when: when, body: body)

#let marker-kind(it) = {
  if it.func() == metadata and type(it.value) == dictionary {
    return it.value.at("slydst", default: none)
  }
  return none
}

// The subslides of `uncover` and `only` are parsed into (first, last) ranges,
// where last is none for open ranges. Accepts 2, (1, 3), "2-", "-3", "1, 3-4".
#let ranges(when) = {
  if type(when) == int {
    return ((when, when),)
  }
  if type(when) == array {
    return when.map(ranges).join()
  }
  let expected = "expected an integer, an array or a string such as \"2\", \"2-\", \"-3\" or \"1, 3-4\""
  if type(when) != str {
    panic("slydst: invalid subslides " + repr(when) + " in `uncover` or `only`, " + expected)
  }
  let result = ()
  for part in when.split(",") {
    let bounds = part.split("-").map(x => x.trim())
    if bounds.len() > 2 or bounds.any(x => x != "" and x.match(regex("^\d+$")) == none) or bounds.all(x => x == "") {
      panic("slydst: invalid subslides " + repr(when) + " in `uncover` or `only`, " + expected)
    }
    let first = if bounds.first() == "" { 1 } else { int(bounds.first()) }
    let last = if bounds.len() == 1 { first } else if bounds.last() == "" { none } else { int(bounds.last()) }
    result.push((first, last))
  }
  return result
}

#let matches(ranges, index) = {
  return ranges.any(((first, last)) => first <= index and (last == none or index <= last))
}

#let last-subslide(ranges) = {
  return calc.max(0, ..ranges.map(((first, last)) => if last == none { first } else { last }))
}

// -----------------------------------------------------------------------------
// 2. Stream
// -----------------------------------------------------------------------------

#let sequence = [].func()
#let styled = { set text(red); [a] }.func()
#let space = [ ].func()

// What an element contains: the number of pauses, the last subslide mentioned
// by `uncover` and `only`, whether it holds something that is repeated or
// hidden in a special way (labels, outlined elements and footnotes), whether
// it holds an `only`, and its footnotes.
#let scan(it) = {
  let info = (pauses: 0, last: 0, special: false, only: false, notes: ())
  let kind = marker-kind(it)
  let values = ()
  if kind == "pause" {
    info.pauses = 1
  } else if kind != none {
    info.last = last-subslide(ranges(it.value.when))
    info.only = kind == "only"
    values = (it.value.body,)
  } else {
    if it.func() == footnote and type(it.body) == content {
      info.notes.push(it)
    }
    info.special = it.has("label") or it.func() in (heading, figure, footnote)
    values = it.fields().values()
  }
  for value in values {
    // (the rows of a matrix are arrays in an array)
    for child in if type(value) == array { value.flatten() } else { (value,) } {
      if type(child) == content {
        let other = scan(child)
        info.pauses += other.pauses
        info.last = calc.max(info.last, other.last)
        info.special = info.special or other.special
        info.only = info.only or other.only
        info.notes += other.notes
      }
    }
  }
  return info
}

// Elements that can be rebuilt from their fields, with the names of their
// positional arguments. Markers are only supported inside those.
#let bodied = (
  strong, emph, underline, overline, strike, highlight, smallcaps, sub, super,
  box, block, pad, move, scale, hide, par, quote, footnote, heading, figure,
  figure.caption, math.equation, list.item, grid.cell, table.cell, rect,
  square, circle, ellipse,
)
#let variadic = (
  list, enum, terms, grid, table, stack, grid.header, grid.footer,
  table.header, table.footer,
)
#let others = (
  (align, ("alignment", "body")),
  (place, ("alignment", "body")),
  (link, ("dest", "body")),
  (columns, ("count", "body")),
  (rotate, ("angle", "body")),
  (enum.item, ("number", "body")),
  (terms.item, ("term", "description")),
)
#let positional(func) = {
  if func in bodied {
    return ("body",)
  }
  if func in variadic {
    return ("children",)
  }
  for (other, names) in others {
    if func == other {
      return names
    }
  }
  return none
}

// Call the function of an element with its fields.
#let call(func, fields) = {
  let args = ()
  for name in positional(func) {
    if name == "children" {
      args += fields.remove(name, default: ())
    } else if name in fields {
      args.push(fields.remove(name))
    }
  }
  return func(..fields, ..args)
}

// Elements of a paragraph that only style their content. They can be cut in
// two when a paragraph is cut.
#let wrappers = (strong, emph, underline, overline, strike, highlight, smallcaps, link)

// Flatten content into a stream of items, with for each element:
//  - stack: the levels around it, from the outermost: the styles applying to
//    it, and the elements that it is in when flattening to `pieces`,
//  - key: a string identifying this stack,
//  - conds: the `uncover` and `only` it is in,
//  - info: what it contains (see `scan`).
// A loop is used instead of recursion, because each top-level set rule nests
// the remainder of the document one level deeper.
//
// With `pieces`, the item `of` a slide is flattened into the pieces between
// which its paragraph can be cut: text is split into words, and the elements
// that only style their content are entered. The identifiers of the levels
// then start with `pieces`, to differ from those of the rest of the slide.
#let flatten(body, of: (stack: (), key: "", conds: ()), pieces: none) = {
  let items = ()
  let todo = ((body, of.stack, of.key, of.conds),)
  let count = 0
  while todo.len() > 0 {
    let (it, stack, key, conds) = todo.pop()
    let kind = marker-kind(it)
    let id = if pieces == none { count + 1 } else { pieces + str(count + 1) }
    if it.func() == sequence {
      for child in it.children.rev() {
        todo.push((child, stack, key, conds))
      }
    } else if it.func() == styled {
      count += 1
      todo.push((it.child, stack + ((id: id, styles: it.styles),), key + "/" + str(id), conds))
    } else if kind in ("uncover", "only") {
      let body = it.value.body
      todo.push(([#body], stack, key, conds + ((kind: kind, when: ranges(it.value.when)),)))
    } else if pieces != none and it.func() in wrappers and not it.has("label") {
      count += 1
      todo.push((it.body, stack + ((id: id, elem: it),), key + "/" + str(id), conds))
    } else if pieces != none and it.func() == text and not it.has("label") {
      for (n, word) in it.text.split(" ").enumerate() {
        for piece in (if n > 0 { [ ] }, if word != "" { [#word] }) {
          if piece != none {
            items.push((elem: piece, stack: stack, key: key, conds: conds, info: scan(piece)))
          }
        }
      }
    } else {
      items.push((elem: it, stack: stack, key: key, conds: conds, info: scan(it)))
    }
  }
  return items
}

// Hidden elements get an additional level on their stack.
#let hidden-level = (id: "hide", styles: none)

// Nest a stream back into content: consecutive items are wrapped together in
// the levels of their stacks that they share.
#let unflatten(items) = {
  let wrap(level, children) = {
    if "elem" in level {
      call(level.elem.func(), (..level.elem.fields(), body: children.join()))
    } else if level == hidden-level {
      hide(children.join())
    } else {
      styled(children.join(), level.styles)
    }
  }
  let open = ((none, ()),) // levels being filled, with their children
  let path = () // identifiers of these levels
  let key = ""
  for item in items {
    if item.key != key {
      let common = 0
      let depth = calc.min(path.len(), item.stack.len())
      while common < depth and path.at(common) == item.stack.at(common).id {
        common += 1
      }
      while path.len() > common {
        let (level, children) = open.pop()
        let _ = path.pop()
        open.last().at(1).push(wrap(level, children))
      }
      for level in item.stack.slice(common) {
        open.push((level, ()))
        path.push(level.id)
      }
      key = item.key
    }
    open.last().at(1).push(item.elem)
  }
  while open.len() > 1 {
    let (level, children) = open.pop()
    open.last().at(1).push(wrap(level, children))
  }
  return open.first().at(1).join()
}

// -----------------------------------------------------------------------------
// 3. Subslide
// -----------------------------------------------------------------------------

// Elements that only have a meaning directly inside their parent, and can
// thus not be wrapped in `hide`. Their content is hidden instead.
#let structural = (
  figure.caption,
  grid.cell, grid.header, grid.footer, grid.hline, grid.vline,
  table.cell, table.header, table.footer, table.hline, table.vline,
)

// Items that Typst gathers into lists, with the function of their list.
#let listed = ((list.item, list), (enum.item, enum), (terms.item, terms))
#let list-of(func) = {
  for (item, list) in listed {
    if func == item {
      return list
    }
  }
  return none
}

// A list with some of the items of a larger list, for when it is split. The
// numbers of an enumeration are aligned on the widest number of its list, so
// a part is indented by what its numbers lack compared to all numbers.
//
// When `continued`, the list is the end of an item that started on the
// previous page: its marker, number or term is hidden.
#let sublist(func, fields, items, numbers, all-numbers, continued: false) = {
  if func != enum and not continued {
    return func(..fields, ..items)
  }
  if func == terms {
    // Without term, a description is only indented
    return context pad(left: terms.indent + terms.hanging-indent, items.map(item => item.description).join(parbreak()))
  }
  if func == list {
    return context {
      // The marker of the items, but not of the lists inside them
      let marker = fields.at("marker", default: list.marker)
      let at(depth) = {
        if type(marker) == function { marker(depth) } else if type(marker) == array { marker.at(calc.rem(depth, marker.len())) } else { marker }
      }
      list(..fields + (marker: depth => if depth == 0 { hide(at(0)) } else { at(depth) }), ..items)
    }
  }
  let item(body, number) = enum.item(number, if body.func() == enum.item { body.body } else { body })
  context {
    let width(numbers) = measure(enum(..fields, ..numbers.map(number => enum.item(number)[]))).width
    let lack = width(all-numbers) - width(numbers)
    let align = fields.at("number-align", default: enum.number-align).x
    let share = if align in (start, left) { 0 } else if align == center { 0.5 } else { 1 }
    let pattern = fields.at("numbering", default: enum.numbering)
    enum(..fields + (
      indent: fields.at("indent", default: enum.indent) + share * lack,
      body-indent: fields.at("body-indent", default: enum.body-indent) + (1 - share) * lack,
      numbering: if continued { (..numbers) => hide(numbering(pattern, ..numbers)) } else { pattern },
    ), ..items.zip(numbers).map(x => item(..x)))
  }
}

// The spacing between two parts of a list is the one between its items.
#let list-gap(func, fields) = context {
  let spacing = fields.at("spacing", default: func.spacing)
  if spacing == auto {
    spacing = if fields.at("tight", default: true) { par.leading } else { par.spacing }
  }
  v(spacing, weak: true)
}

// The context `ctx` of a transformation is made of
//  - index: the subslide,
//  - repeated: whether the slide was already shown at a previous subslide,
//  - mode: "show" to hide what is not visible yet, "hide" to hide everything,
//    and "strip" to only remove the markers, inside what is already hidden,
//  - pages: for an overflowing slide, the page of each item, of which only
//    those from `first-page` to `last-page` are kept (none otherwise).
// The state `st` is made of the number of pauses encountered so far and of
// the labels already attached at a previous subslide.

// Rebuild an element from its fields, with its content transformed.
#let rebuild(it, info, ctx, st, walk) = {
  let func = it.func()
  let names = positional(func)
  if names == none {
    if info.pauses > 0 or info.last > 0 {
      panic(
        "slydst: `pause`, `uncover` and `only` cannot be used inside `" + repr(func) + "`. " +
        "They can be used directly in a slide and inside common elements (blocks, lists, tables, figures, etc.). " +
        "Try to put the whole `" + repr(func) + "` in `uncover` or `only` instead."
      )
    }
    return (it, st)
  }
  let fields = it.fields()
  let label = fields.remove("label", default: none)
  let result = none

  if func in (list, enum, terms) and ctx.mode == "show" {
    // A list is split into runs of visible and hidden children
    let runs = ()
    let number = fields.at("start", default: auto)
    number = if type(number) == int { number } else { 1 }
    for child in fields.remove("children", default: ()) {
      let shown = st.pauses < ctx.index
      (child, st) = walk(child, (..ctx, mode: if shown { "show" } else { "strip" }), st)
      if func == enum and child.func() == enum.item and type(child.at("number", default: none)) == int {
        number = child.number
      }
      if runs.len() == 0 or runs.last().shown != shown {
        runs.push((shown: shown, items: (), numbers: ()))
      }
      runs.last().items.push(child)
      runs.last().numbers.push(number)
      number += 1
    }
    if runs.all(run => run.shown) {
      result = func(..fields, ..runs.map(run => run.items).join())
    } else {
      let numbers = runs.map(run => run.numbers).join()
      let parts = runs.map(run => {
        let part = sublist(func, fields, run.items, run.numbers, numbers)
        if run.shown { part } else { hide(part) }
      })
      return (parts.join(list-gap(func, fields)), st)
    }
  } else {
    // The content is in the fields, or in the arrays in the fields
    for (name, value) in fields {
      if type(value) == content {
        (value, st) = walk(value, ctx, st)
      } else if type(value) == array {
        let children = ()
        for child in value {
          if type(child) == content {
            (child, st) = walk(child, ctx, st)
          }
          children.push(child)
        }
        value = children
      }
      fields.insert(name, value)
    }
    if ctx.repeated and func in (heading, figure) {
      // Outlined at the first subslide only
      fields.insert("outlined", false)
    }
    if ctx.mode == "hide" and func in (grid.cell, table.cell) {
      let _ = fields.remove("fill", default: none)
    }
    if ctx.mode == "strip" and func == footnote and type(fields.body) == content {
      // The note is not in the hidden element but at the bottom of the page,
      // where it is hidden by `hide-notes`
      fields.body = hide(fields.body)
    }
    result = call(func, fields)
  }

  // A label is attached the first time that its element is visible
  if label != none and ctx.mode == "show" and str(label) not in st.labels {
    st.labels.insert(str(label), true)
    result = [#result#label]
  }
  return (result, st)
}

// Find the lists that Typst will make in a stream: consecutive items of the
// same kind, that are tight when no item is separated by a paragraph break.
// Returns the lists and, for each item of the stream, its list and its number
// in this list. The parts of an item (see `parts`) share its number.
#let find-lists(items) = {
  let lists = ()
  let memberships = ()
  let current = none
  let broken = false
  let number = 1
  for item in items {
    let func = item.elem.func()
    let membership = none
    if func == parbreak {
      broken = true
    } else if func != space and func != metadata {
      let kind = list-of(func)
      if kind == none {
        current = none
      } else {
        let part = item.at("part", default: none)
        if current == none or lists.at(current).func != kind {
          lists.push((func: kind, fields: (tight: true), split: false, numbers: (), page: none))
          current = lists.len() - 1
          number = 1
        } else if broken {
          lists.at(current).fields.tight = false
        } else if part != none and not part.first {
          number -= 1
        }
        if func == enum.item and type(item.elem.at("number", default: none)) == int {
          number = item.elem.number
        }
        lists.at(current).numbers.push(number)
        membership = (list: current, number: number)
        number += 1
      }
      broken = false
    }
    memberships.push(membership)
  }
  return (lists, memberships)
}

// Transform the items of a stream, one by one: the markers are removed and
// the elements are rebuilt. The result is a list of entries, to `assemble`.
#let resolve(items, ctx, st, walk) = {
  let (lists, memberships) = find-lists(items)

  // Remove the markers, decide what is shown and transform the elements
  let entries = ()
  for (index, (item, membership)) in items.zip(memberships).enumerate() {
    let (elem, info, conds) = (item.elem, item.info, item.conds)
    if marker-kind(elem) == "pause" {
      st.pauses += 1
      continue
    }
    if not conds.all(c => c.kind != "only" or matches(c.when, ctx.index)) {
      st.pauses += info.pauses
      continue
    }
    let page = if ctx.pages == none { 0 } else { ctx.pages.at(index) }
    if ctx.pages != none and (page < ctx.first-page or page > ctx.last-page) {
      st.pauses += info.pauses
      if membership != none {
        // What remains of the list should keep its spacing and numbers
        lists.at(membership.list).split = true
      }
      continue
    }
    let shown = ctx.mode == "strip" or (
      ctx.mode == "show" and st.pauses < ctx.index and conds.all(c => c.kind != "uncover" or matches(c.when, ctx.index))
    )
    let wrapped = not shown and elem.func() not in structural
    let mode = if shown { ctx.mode } else if wrapped { "strip" } else { "hide" }
    if info.pauses > 0 or info.last > 0 or info.special or mode == "hide" {
      (elem, st) = rebuild(elem, info, (..ctx, mode: mode, pages: none), st, walk)
    }
    if membership != none {
      // A list is split when it is partially hidden or on several pages
      let list = lists.at(membership.list)
      lists.at(membership.list).split = list.split or not shown or (list.page != none and list.page != page)
      lists.at(membership.list).page = page
    }
    entries.push((
      index: index,
      elem: elem,
      stack: item.stack + if wrapped { (hidden-level,) } else { () },
      key: item.key + if wrapped { "/hide" } else { "" },
      shown: shown,
      membership: membership,
      page: page,
      part: item.at("part", default: none),
    ))
  }

  return (entries, lists, st)
}

// Elements that are known to start a new block, and elements that are known
// to be in a paragraph. The entries of a stream are indeed also the pieces of
// its paragraphs (words, spaces, bold text, etc.).
#let blocks = (
  parbreak, pagebreak, colbreak, v, list.item, enum.item, terms.item, list,
  enum, terms, block, figure, heading, table, grid, stack, pad, align,
  columns, place, rect, square, circle, ellipse, outline, bibliography,
)
#let inlines = (
  text, strong, emph, underline, overline, strike, highlight, smallcaps, sub,
  super, link, box, h, footnote, ref, cite, smartquote, math.equation, raw,
)
#let is-block(it) = {
  return it.func() in blocks or (it.func() in (math.equation, raw, quote) and it.at("block", default: false))
}

// Where a paragraph can be cut: for each item, whether it is a word that
// follows a space, after an element that is known to be in a paragraph.
#let paragraph-cuts(items) = {
  let cuts = ()
  let inside = false
  let spaced = false
  for item in items {
    let func = item.elem.func()
    cuts.push(inside and spaced and func == text)
    if func == space {
      spaced = true
    } else {
      inside = func in inlines and not is-block(item.elem)
      spaced = false
    }
  }
  return cuts
}

// The last line of the first part of a paragraph that is cut is justified as
// its other lines.
#let paragraph-end = context linebreak(justify: par.justify)

// Typst lays out the notes of a page with the styles shared by the blocks of
// the page. A mark at the outer level of the slide, at the beginning of each
// page, makes these the styles of the slide, with which the notes are
// measured (see `notes-height`). Weak spacing at the top of a page vanishes.
#let page-mark = v(0pt, weak: true)

// The name of the field with the content of a list item.
#let body-name(it) = if it.func() == terms.item { "description" } else { "body" }

// Add content to a list item, to join two of its parts (see `parts`).
#let join-item(it, body) = {
  let fields = it.fields()
  fields.insert(body-name(it), fields.at(body-name(it)) + body)
  return call(it.func(), fields)
}

// Assemble entries into a stream. The lists to split are made of several
// lists: a run of consecutive items of the same list, that are on the same
// page and all visible or all hidden with the same styles, makes a list. The
// spaces after a run are kept apart until the run is over. A page break is
// added where the page changes.
#let assemble(entries, lists) = {
  // Join the parts of an item that are on the same page, which only remain
  // when measuring. Without its first part, an item is `continued`.
  let joined = ()
  let rest = () // for each joined entry, the bodies of its other parts
  for entry in entries {
    let last = joined.at(-1, default: (part: none))
    if entry.part != none and last.part != none and entry.part.id == last.part.id and entry.page == last.page {
      let body = entry.elem.at(body-name(entry.elem))
      rest.last().push(if entry.shown == last.shown { body } else { hide(body) })
    } else {
      joined.push((..entry, continued: entry.part != none and not entry.part.first))
      rest.push(())
    }
  }
  joined = joined.zip(rest).map(((entry, rest)) => {
    if rest.len() > 0 { entry.elem = join-item(entry.elem, rest.join()) }
    entry
  })

  let result = ()
  let run = none
  let spaces = ()
  for entry in joined + (none,) {
    let list = if entry != none and entry.membership != none { lists.at(entry.membership.list) }
    let split = list != none and list.split
    if run != none {
      let same = split and entry.membership.list == run.membership.list
      let alike = same and entry.shown == run.shown and entry.key == run.key and entry.page == run.page
      if alike and not entry.continued and not run.continued {
        run.items.push(entry.elem)
        run.numbers.push(entry.membership.number)
        spaces = ()
        continue
      }
      if not split and entry != none and entry.elem.func() in (space, parbreak) {
        spaces.push(entry)
        continue
      }
      let whole = lists.at(run.membership.list)
      result.push((
        ..run,
        elem: sublist(whole.func, whole.fields, run.items, run.numbers, whole.numbers, continued: run.continued),
      ))
      if same {
        result.push((..entry, elem: list-gap(whole.func, whole.fields)))
      } else {
        result += spaces
      }
      run = none
      spaces = ()
    }
    if split {
      run = (..entry, items: (entry.elem,), numbers: (entry.membership.number,))
    } else if entry != none {
      result.push(entry)
    }
  }
  if entries.len() == 0 or entries.first().page == entries.last().page {
    return result
  }
  let paged = ()
  for (n, item) in result.enumerate() {
    if n > 0 and item.page > result.at(n - 1).page {
      paged.push((elem: pagebreak(weak: true), stack: (), key: "", page: item.page))
      paged.push((elem: page-mark, stack: (), key: "", page: item.page))
    }
    paged.push(item)
  }
  return paged
}

#let transform(items, ctx, st, walk) = {
  let (entries, lists, st) = resolve(items, ctx, st, walk)
  return (assemble(entries, lists), st)
}

// Transform content.
#let walk(body, ctx, st) = {
  let (items, st) = transform(flatten(body), ctx, st, walk)
  let result = unflatten(items)
  return (if result == none { [] } else { result }, st)
}

// -----------------------------------------------------------------------------
// 4. Slides
// -----------------------------------------------------------------------------

// Go back to the beginning of the page that is repeated, from the last `end`
// to the last `begin`: the counters are rewound by what they increased, and
// the page counter by the number of pages (more than one when an element is
// longer than a page). The updates are relative to the current values, since
// an update depending on the value of a counter at an earlier subslide would
// only converge one slide at a time.
#let rewind(counters) = context {
  let last(label) = query(selector(label).before(here())).at(-1, default: none)
  let (begin, end) = (<slydst-begin>, <slydst-end>).map(last)
  let pages = if begin == none or end == none { 1 } else { end.location().page() - begin.location().page() + 1 }
  counter(page).update(n => n - pages)
  [#metadata(pages)<slydst-repeat>]
  if begin == none or end == none {
    return
  }
  for c in counters {
    let before = c.at(begin.location())
    let after = c.at(end.location())
    c.update((..levels) => {
      let levels = range(after.len()).map(n => {
        levels.pos().at(n, default: 0) + before.at(n, default: 0) - after.at(n)
      })
      // A level that did not exist before (a first subtitle) is removed
      while levels.len() > 1 and levels.last() == 0 {
        let _ = levels.pop()
      }
      levels
    })
  }
}

// The size available for content on the current page.
#let page-size() = {
  let margin = page.margin
  let size(length, sides) = {
    if length == auto {
      return auto
    }
    for side in sides {
      let side = if type(margin) == dictionary { margin.at(side, default: auto) } else { margin }
      if side == auto {
        length -= 2.5 / 21 * calc.min(page.width, page.height)
      } else {
        let side = side + 0% + 0pt
        length -= side.length.to-absolute() + side.ratio * length
      }
    }
    return length
  }
  return (width: size(page.width, ("left", "right")), height: size(page.height, ("top", "bottom")))
}

// The footnotes of some items.
#let notes-of(items) = items.map(item => item.info.notes).join(default: ())

// The height of the notes of some footnotes at the bottom of a page, as
// Typst lays them out: a clearance, then a gap above each note. They are
// laid out with the styles of the slide (see `page-mark`).
#let notes-height(notes, width) = {
  if notes.len() == 0 {
    return 0pt
  }
  let entry(note) = {
    set text(0.85em)
    set par(leading: 0.5em)
    h(footnote.entry.indent) + super[1] + note.body
  }
  let gap = footnote.entry.gap.to-absolute()
  let heights = notes.map(note => gap + measure(width: width, entry(note)).height)
  return footnote.entry.clearance.to-absolute() + heights.sum()
}

// Cut a list item of a slide into parts, between the blocks of its body (the
// items of the lists inside it, its paragraphs, etc.) and between the words
// of its paragraphs, such that a page can be broken there. A part that starts
// with a word continues the paragraph of the previous part (`word`). The
// parts on the same page are joined back afterwards. A pause between two
// parts is put between them in the slide, since it is then between two pages
// when the parts are.
#let parts(item, id, width) = {
  let it = item.elem
  if list-of(it.func()) == none or it.has("label") or item.info.last > 0 {
    return (item,)
  }
  // Its words are only cut when it has enough lines to be cut (see `paginate`)
  let lines = 2 + int(text.costs.orphan > 0%) + int(text.costs.widow > 0%)
  let words = measure(width: width, it).height >= measure(width: width, (([x],) * lines).join(linebreak())).height - 0.01pt
  let pieces = flatten(it.at(body-name(it)), pieces: if words { "part" + str(id) + "." })
  // The lists inside keep their numbers when they are cut
  pieces = pieces.zip(find-lists(pieces).at(1)).map(((piece, membership)) => {
    if piece.elem.func() == enum.item and not piece.elem.has("label") {
      piece.elem = enum.item(membership.number, piece.elem.body)
    }
    piece
  })
  // A part ends before or after a block or before a word, and has more than
  // spaces and pauses
  let paused(piece) = marker-kind(piece.elem) == "pause"
  let empty(piece) = piece.elem.func() in (space, parbreak) or paused(piece)
  let cuts = if words { paragraph-cuts(pieces) } else { (false,) * pieces.len() }
  let groups = ((),)
  let words = (false,) // whether each part starts with a word
  for (n, piece) in pieces.enumerate() {
    let boundary = n > 0 and (is-block(piece.elem) or is-block(pieces.at(n - 1).elem))
    if (boundary or cuts.at(n)) and not empty(piece) and not groups.last().all(empty) {
      groups.push(())
      words.push(not boundary)
    }
    groups.last().push(piece)
  }
  if groups.len() == 1 {
    return (item,)
  }
  let result = ()
  for (n, group) in groups.enumerate() {
    let end = group.len()
    if n < groups.len() - 1 {
      // What follows the last pause at the end of the part is kept in it
      while end > 0 and empty(group.at(end - 1)) {
        end -= 1
      }
      let pause = group.slice(end).position(paused)
      end = if pause == none { group.len() } else { end + pause }
    }
    let body = unflatten(group.slice(0, end))
    let elem = call(it.func(), it.fields() + ((body-name(it)): [#body]))
    result.push((..item, elem: elem, info: scan(elem), part: (id: id, first: n == 0, word: words.at(n))))
    result += group.slice(end).filter(paused).map(piece => (..item, elem: piece.elem, info: piece.info))
  }
  return result
}

// Join back the parts of the items of a slide that are on the same page,
// with the pauses between them, such that what is hidden in an item is
// handled as in any element. The first part of a paragraph that is cut at
// the end of a page is closed by a line break, as when it was measured.
#let join-parts(slide, pages) = {
  let joined = ()
  let joined-pages = ()
  let rest = () // for each joined item, what is added to its body
  let pauses = () // since the last part
  let cuts = paragraph-cuts(slide)
  let previous = none // the last item with a page
  for (n, (item, page)) in slide.zip(pages).enumerate() {
    let last = joined.at(-1, default: (:))
    if "part" in last and marker-kind(item.elem) == "pause" {
      pauses.push(item)
      continue
    }
    if cuts.at(n) and page != none and previous != none and page > previous.page {
      // A paragraph is cut at the end of the page
      joined.push((..previous.item, elem: paragraph-end, info: scan(paragraph-end)))
      joined-pages.push(previous.page)
      rest.push(())
    }
    if page != none {
      previous = (item: item, page: page)
    }
    let same = "part" in item and "part" in last and item.part.id == last.part.id
    if same and page == joined-pages.last() {
      rest.last() += pauses.map(item => item.elem) + (item.elem.at(body-name(item.elem)),)
    } else {
      if same and item.part.word {
        // The paragraph is cut at the end of the page
        rest.last().push(paragraph-end)
      }
      joined += pauses + (item,)
      joined-pages += (none,) * pauses.len() + (page,)
      rest += ((),) * pauses.len() + ((),)
    }
    pauses = ()
  }
  joined = joined.zip(rest).map(((item, rest)) => {
    if rest.len() == 0 {
      return item
    }
    let elem = join-item(item.elem, rest.join())
    (..item, elem: elem, info: scan(elem))
  })
  return (joined + pauses, joined-pages + (none,) * pauses.len())
}

// The page of each entry of a slide. Typst cannot tell where it will break
// the pages, so this is found by measuring: a page takes as many of the next
// entries as fit on it, with their notes. A page can start before a block or
// in a paragraph. As in Typst, a paragraph is not cut after its first line
// (an orphan) or before its last one (a widow), unless their cost is 0%.
#let paginate(slide, entries, lists, size) = {
  let lists = lists.map(list => (..list, split: true))
  let count = entries.len()
  // A paragraph is cut before a word, at the top level or in a list item
  let words = entries.map(entry => entry.part != none and entry.part.word)
  let cuts = paragraph-cuts(entries).zip(words).map(((cut, word)) => cut or word)
  // The height of some entries, with the end of a paragraph that is cut
  // added as in `assemble` and `join-parts`
  let height(first, last) = {
    let entries = entries.slice(first, last)
    if last < count and words.at(last) {
      entries.last().elem = join-item(entries.last().elem, paragraph-end)
    } else if last < count and cuts.at(last) {
      entries.push((..entries.last(), elem: paragraph-end, part: none, membership: none))
    }
    let body = unflatten(assemble(entries, lists))
    return measure(width: size.width, [#body]).height
  }
  let fits(first, last) = {
    let notes = notes-of(entries.slice(first, last).map(entry => slide.at(entry.index)))
    // Typst does not accept content that is even slightly too high, so the
    // tolerance for rounding errors is taken below the available height
    return height(first, last) + notes-height(notes, size.width) <= size.height - 0.01pt
  }
  let blocked = entries.map(entry => is-block(entry.elem))
  let breaks = range(1, count).filter(n => blocked.at(n - 1) or blocked.at(n) or cuts.at(n))
  breaks.push(count)
  // Whether an entry is in the same paragraph as the previous one
  let continues(n) = words.at(n) or not (blocked.at(n - 1) or blocked.at(n))

  let pages = ()
  let first = 0
  let next = 0 // the first break after the beginning of the page
  while first < count {
    // Find the end of the page by bisection (it goes at least to the next break)
    let (low, high) = (next, breaks.len() - 1)
    while low < high {
      let middle = calc.div-euclid(low + high + 1, 2)
      if fits(first, breaks.at(middle)) {
        low = middle
      } else {
        high = middle - 1
      }
    }
    let end = breaks.at(low)
    if end < count and cuts.at(end) {
      // The paragraph that is cut, from `start` (or from the top of the page)
      let start = end
      while start > first and continues(start) {
        start -= 1
      }
      let stop = end
      while stop < count and continues(stop) {
        stop += 1
      }
      let line = height(end, end + 1) + 0.01pt
      let found = low
      if text.costs.widow > 0% and height(end, stop) <= line {
        // A single line would remain: it takes the line before with it
        let whole = height(start, end)
        while low > next and height(start, breaks.at(low)) > whole - 0.01pt {
          low -= 1
        }
      }
      if text.costs.orphan > 0% and height(start, breaks.at(low)) <= line {
        // A single line would be left: the paragraph is not cut, if it can
        low = if start > first { breaks.position(n => n == start) } else { found }
      }
      end = breaks.at(low)
    }
    pages += (pages.at(-1, default: -1) + 1,) * (end - first)
    first = end
    next = low + 1
  }
  return pages
}

// The pages changed by each subslide, given the page of each entry: from the
// page of what comes after the previous pause, to the page of what comes
// before its own pause.
#let changed-pages(slide, entries, pages, total) = {
  let page-of = (none,) * slide.len()
  for (entry, page) in entries.zip(pages) {
    if entry.elem.func() not in (space, parbreak) {
      page-of.at(entry.index) = page
    }
  }
  let before = () // page of what comes before each pause
  let after = () // page of what comes after each pause
  let current = 0
  for (item, page) in slide.zip(page-of) {
    if page != none {
      after += (page,) * (before.len() - after.len())
      current = page
    }
    before += (current,) * item.info.pauses
    if page != none {
      after += (page,) * (before.len() - after.len())
    }
  }
  let last = pages.at(-1, default: 0)
  after += (last,) * (before.len() - after.len())
  return range(1, total + 1).map(index => {
    let last = if index <= before.len() { before.at(index - 1) } else { last }
    let first = if index == 1 or after.len() == 0 { 0 } else { after.at(calc.min(index - 1, after.len()) - 1) }
    (first: calc.min(first, last), last: last)
  })
}

// Replace a slide by its subslides (or by its last one without `subslides`,
// with all its pages).
//
// A slide that overflows continues on other pages. In this case, a subslide
// is only made of the pages that it changes, and its last page is repeated by
// the next subslide. The pages are broken where found by `paginate`, between
// elements or between the words of a paragraph, such that a page is the same
// each time it is repeated.
#let repeat-slide(slide, subslides, counters) = {
  let pauses = slide.map(item => item.info.pauses).sum(default: 0)
  let last = calc.max(0, ..slide.map(item => calc.max(item.info.last, ..item.conds.map(c => last-subslide(c.when)))))
  if pauses == 0 and last == 0 {
    return slide
  }
  let total = calc.max(pauses + 1, last)
  let ctx = (index: total, mode: "show", repeated: false, pages: none)
  let st = (pauses: 0, labels: (:))
  // Without `subslides`, the last subslide is completed with all its pages
  let indices = if subslides { range(1, total + 1) } else { (total,) }

  // The levels shared by all the elements stay around the subslides. A level
  // identifies those above it, so only the last one needs to be compared.
  let stack = slide.first().stack
  for item in slide {
    stack = stack.slice(0, calc.min(stack.len(), item.stack.len()))
    while stack.len() > 0 and stack.last().id != item.stack.at(stack.len() - 1).id {
      let _ = stack.pop()
    }
  }
  let key = stack.map(level => "/" + str(level.id)).join(default: "")
  let slide = slide.map(item => (..item, stack: item.stack.slice(stack.len())))

  // The content of a subslide, with `begin` before the page that is repeated
  let subslide(slide, index, labels, ..pages) = {
    let ctx = (..ctx, index: index, repeated: index > indices.first(), ..pages.named())
    let (entries, lists, st) = resolve(slide, ctx, (..st, labels: labels), walk)
    let items = assemble(entries, lists)
    let begin = items.position(item => item.page == ctx.at("last-page", default: 0) and item.elem.func() != pagebreak)
    let begin = if begin == none { items.len() } else { begin }
    items.insert(begin, (..items.at(begin, default: (stack: (), key: "")), elem: [#metadata("slydst-begin")<slydst-begin>]))
    return (unflatten(items), st.labels)
  }
  // The same without labels, to measure it
  let draft(slide, index) = {
    let (entries, lists, _) = resolve(slide, (..ctx, index: index), st, walk)
    return (entries, lists)
  }
  // The slide with its paragraphs in pieces and its list items in parts, to
  // cut them
  let pieces = width => slide.enumerate().map(((n, item)) => {
    if item.elem.func() == text or item.elem.func() in wrappers {
      flatten(item.elem, of: item, pieces: "piece" + str(n) + ".")
    } else {
      parts(item, n, width)
    }
  }).join()
  // What a subslide has, when some content is only on some subslides
  let varies = slide.any(item => item.info.only or item.conds.any(c => c.kind == "only"))
  let present(index) = slide.filter(item => item.conds.all(c => c.kind != "only" or matches(c.when, index)))

  // Overflow is only known during layout, where the slide can be measured.
  // The usual case is prepared beforehand, since what follows is evaluated
  // each time the document is laid out.
  let usual = ()
  let labels = (:)
  for index in indices {
    let (body, new) = subslide(slide, index, labels)
    labels = new
    usual.push(body)
  }

  let body = context {
    let size = page-size()
    let fits(index) = {
      let notes = notes-height(notes-of(present(index)), size.width)
      measure(width: size.width, usual.at(index - indices.first())).height + notes <= size.height - 0.01pt
    }
    // Subslides have the same layout, unless their content varies
    let overflows = size.height != auto and (if varies { indices } else { (total,) }).any(index => not fits(index))

    let labels = (:)
    let changed = none // the pages changed by each subslide
    let paged = none // the slide and the page of each of its items
    for index in indices {
      let body = usual.at(index - indices.first())
      let repeated = true
      if overflows {
        if changed == none or varies {
          let slide = pieces(size.width)
          let (entries, lists) = draft(slide, if varies { index } else { total })
          let entry-pages = paginate(slide, entries, lists, size)
          changed = changed-pages(slide, entries, entry-pages, total)
          let pages = (none,) * slide.len()
          for (entry, page) in entries.zip(entry-pages) {
            pages.at(entry.index) = page
          }
          paged = join-parts(slide, pages)
        }
        let (first, last) = changed.at(index - 1)
        if not subslides {
          first = 0
        }
        repeated = index > 1 and first == changed.at(index - 2).last
        (body, labels) = subslide(paged.at(0), index, labels, pages: paged.at(1), first-page: first, last-page: last)
      }
      if index > indices.first() {
        pagebreak()
        if repeated {
          rewind(counters)
        }
      }
      page-mark
      body
      [#metadata("slydst-end")<slydst-end>]
    }
  }
  return ((elem: body, stack: stack, key: key),)
}

// Cut the document into slides, at slide titles and page breaks, and repeat
// the slides.
#let break-slides(body, subslides: true, counters: ()) = {
  let result = ()
  let slide = ()
  for item in flatten(body) + (none,) {
    let func = if item != none { item.elem.func() }
    let level = if func == heading {
      let level = item.elem.at("level", default: auto)
      if level == auto { item.elem.at("depth", default: 1) } else { level }
    }
    let boundary = func == pagebreak or (func == heading and level <= 2)
    if item != none and (not boundary or item.conds.len() > 0) {
      slide.push(item)
      continue
    }
    result += repeat-slide(slide, subslides, counters)
    slide = ()
    if item != none {
      result.push(item)
    }
  }
  return unflatten(result)
}

// Markers that are still in the document were in content that is only
// produced during layout, where they cannot be handled.
#let check-markers() = context {
  for it in query(metadata) {
    let kind = marker-kind(it)
    if kind != none {
      panic(
        "slydst: `" + kind + "` cannot be used on page " + str(it.location().page()) + ", " +
        "inside content that is only produced during layout (`context`, show rules, or " +
        "functions of other packages such as drawings). " +
        "Try to put this whole content in `uncover` or `only` instead."
      )
    }
  }
}

// The note of a hidden footnote is hidden, and so is the line above the notes
// of a page when they are all hidden. Typst lays out this line only once for
// all pages, so it is replaced by a line drawn above the first visible note
// of each page.
#let hide-notes(body) = {
  let hidden(note) = type(note.body) == content and note.body.func() == hide
  set footnote.entry(separator: none)
  show footnote.entry: it => {
    if hidden(it.note) {
      return hide(it)
    }
    place(context {
      // Is there a visible note before this one on the page?
      let page = it.note.location().page()
      let first = true
      for note in query(selector(footnote).before(it.note.location(), inclusive: false)).rev() {
        if note.location().page() != page {
          break
        }
        if not hidden(note) {
          first = false
          break
        }
      }
      if first {
        // The gap above a note is relative to the size of the text of the
        // page, of which the text of the notes is 85%
        let gap = footnote.entry.gap
        place(dy: -gap.abs - gap.em * 1em / 0.85, line(length: 30%, stroke: 0.5pt))
      }
    })
    it
  }
  body
}
