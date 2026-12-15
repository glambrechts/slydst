#import "pause.typ": pause, uncover, only, break-slides, check-markers, hide-notes

#let default-color = blue.darken(40%)

#let layouts = (
  "small": ("height": 9cm, "space": 1.4cm),
  "medium": ("height": 10.5cm, "space": 1.6cm),
  "large": ("height": 12cm, "space": 1.8cm),
)
#let layout-space = state("space", v(-0.8cm))

#let slide-numberings = (
  "double": ("format": "1/1", "both": true),
  "single": ("format": "1", "both": false),
)

#let frozen-counters = (
  counter(heading),
  counter(math.equation),
  counter(footnote),
  counter(figure),
  ..(image, table, raw).map(kind => counter(figure.where(kind: kind))),
  ..("definition", "theorem", "lemma", "corollary", "algorithm").map(counter),
)

#show outline.entry: it => {
  show linebreak: [ ]
  it
}

#let title-slide(content) = {
  set page(footer: none)
  set align(horizon)
  context layout-space.get()
  content
  pagebreak(weak: true)
}

// Components
#let frame(content, caption: none) = {
  set block(width: 100%, inset: (x: 0.4em, top: 0.35em, bottom: 0.45em))
  show stack: set block(breakable: false)
  show stack: set block(breakable: false, above: 0.8em, below: 0.5em)
  stack(
    // TODO: remove if none
    block(fill: header-color, radius: (top: 0.2em, bottom: 0cm), caption),
    block(fill: body-color, radius: (top: 0cm, bottom: 0.2em), content),
  )
}

#let slides(
  content,
  title: none,
  subtitle: none,
  date: none,
  authors: none,
  layout: "medium",
  ratio: 4/3,
  title-color: none,
  slide-numbering: "double",
  subslide-numbering: none,
  section-footer: false,
  title-footer: false,
  subslides: true,
  counters: (),
  debug: false,
) = {
  // Parsing
  if layout not in layouts {
    panic("Unknown layout " + layout)
  }
  if slide-numbering != none and slide-numbering not in slide-numberings {
    panic("Unknown slide numbering option " + slide-numbering)
  }
  let (height, space) = layouts.at(layout)
  let width = ratio * height
  layout-space.update(v(- space / 2))

  // Colors
  if title-color == none {
    title-color = default-color
  }

  // Setup
  if title != none {
    set document(title: title)
  }
  if authors != none {
    set document(author: authors)
  } else {
    authors = ()
  }
  set page(
    width: width,
    height: height,
    margin: (x: 0.5 * space, top: space, bottom: 0.6 * space),
    header: context {
      let page = here().page()
      let headings = query(selector(heading.where(level: 2)))
      let heading = headings.rev().find(x => x.location().page() <= page)
      if heading != none {
        set align(top)
        set text(1.4em, weight: "bold", fill: title-color)
        v(space / 2)
        // Subslides are not numbered, only overflowing or broken slides are
        let repeats = selector(<slydst-repeat>).after(heading.location())
        let next = headings.find(x => x.location().page() > page)
        if next != none {
          repeats = repeats.before(next.location())
        }
        let repeats = query(repeats).filter(x => x.location().page() <= page)
        let number = page - heading.location().page() + 1 - repeats.map(x => x.value).sum(default: 0)
        block(heading.body + if number > 1 and subslide-numbering != none [
          #{ numbering(subslide-numbering, number) }
        ])
      }
    },
    header-ascent: 0%,
    footer: [
      #set text(fill: gray, 0.86em)
      #set align(right)
      // #context counter(page).display("1/1", both: true)
      #context {
        if section-footer {
          let sections = query(heading.where(level: 1).before(here()))
          if sections.len() > 0 {
            text(sections.last().body)
          } else if title-footer and document.title != none {
            text(document.title)
          }
          h(1fr)
        }
        if slide-numbering != none {
          let (format, both) = slide-numberings.at(slide-numbering)
          counter(page).display(format, both: both)
        }
      }
    ],
    footer-descent: 0.8em,
  )
  set outline(target: heading.where(level: 1), title: none)

  set bibliography(title: none)

  // Rules
  show heading.where(level: 1): x => {
    pagebreak()
    set page(header: none, footer: none)
    set align(center + horizon)
    set text(1.2em, weight: "bold", fill: title-color)
    v(- space / 2)
    x.body
  }
  show heading.where(level: 2): pagebreak()
  show heading: set text(1.1em, fill: title-color)

  // Components
  show figure.where(kind: "definition"): set figure(supplement: "Definition")
  show figure.where(kind: "definition"): f => frame(f.body, caption: f.caption)
  show figure.where(kind: "theorem"): set figure(supplement: "Theorem")
  show figure.where(kind: "theorem"): f => frame(f.body, caption: f.caption)
  show figure.where(kind: "lemma"): set figure(supplement: "Lemma")
  show figure.where(kind: "lemma"): f => frame(f.body, caption: f.caption)
  show figure.where(kind: "corollary"): set figure(supplement: "Corollary")
  show figure.where(kind: "corollary"): f => frame(f.body, caption: f.caption)
  show figure.where(kind: "algorithm"): set figure(supplement: "Algorithm")
  show figure.where(kind: "algorithm"): f => frame(f.body, caption: f.caption)

  // Title
  if title != none {
    if (type(authors) != array) {
      authors = (authors,)
    }
    title-slide[
      #text(2.0em, weight: "bold", fill: title-color, title)
      #v(1.4em, weak: true)
      #if subtitle != none { text(1.1em, weight: "bold", subtitle) }
      #if subtitle != none and date != none { text(1.1em)[ \- ] }
      #if date != none { text(1.1em, date) }
      #v(1em, weak: true)
      #if subtitle != none or date != none {
        place(bottom, authors.join(", ", last: " and "))
      } else {
        align(left, authors.join(", ", last: " and "))
      }
    ]
  }

  // Content
  hide-notes(break-slides(content, subslides: subslides, counters: frozen-counters + counters))
  check-markers()
}

#let frame(content, counter: none, title: none, fill-body: none, fill-header: none, radius: 0.2em) = {
  let header = none

  if fill-header == none and fill-body == none {
    fill-header = default-color.lighten(75%)
    fill-body = default-color.lighten(85%)
  }
  else if fill-header == none {
    fill-header = fill-body.darken(10%)
  }
  else if fill-body == none {
    fill-body = fill-header.lighten(50%)
  }

  if radius == none {
    radius = 0pt
  }

  if counter == none and title != none {
    header = [*#title.*]
  } else if counter != none and title == none {
    header = [*#counter.*]
  } else {
    header = [*#counter:* #title.]
  }

  show stack: set block(breakable: false, above: 0.8em, below: 0.5em)

  stack(
    block(
      width: 100%,
      inset: (x: 0.6em, top: 0.35em, bottom: 0.45em),
      fill: fill-header,
      radius: (top: radius, bottom: 0cm),
      header,
    ),
    block(
      width: 100%,
      inset: (x: 0.6em, top: 0.45em, bottom: 0.45em),
      fill: fill-body,
      radius: (top: 0cm, bottom: radius),
      content,
    ),
  )
}

#let d = counter("definition")
#let definition(content, title: none, ..options) = {
  d.step()
  frame(
    counter: context d.display(x => "Definition " + str(x)),
    title: title,
    content,
    ..options,
  )
}

#let t = counter("theorem")
#let theorem(content, title: none, ..options) = {
  t.step()
  frame(
    counter: context t.display(x => "Theorem " + str(x)),
    title: title,
    content,
    ..options,
  )
}

#let l = counter("lemma")
#let lemma(content, title: none, ..options) = {
  l.step()
  frame(
    counter: context l.display(x => "Lemma " + str(x)),
    title: title,
    content,
    ..options,
  )
}

#let c = counter("corollary")
#let corollary(content, title: none, ..options) = {
  c.step()
  frame(
    counter: context c.display(x => "Corollary " + str(x)),
    title: title,
    content,
    ..options,
  )
}

#let a = counter("algorithm")
#let algorithm(content, title: none, ..options) = {
  a.step()
  frame(
    counter: context a.display(x => "Algorithm " + str(x)),
    title: title,
    content,
    ..options,
  )
}

// TODO: add other classical elements (e.g., remarks)

// TODO: do not duplicate code
// TODO: deal with case where no more pause after last block (next-pause is none)
// #let definition = figure.with(kind: "Definition")
// #show

// #let d = counter("definition")
// #let definition(content, title: none) = {
//   frame(caption: title, content)
// }
