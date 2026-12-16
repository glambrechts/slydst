#import "@preview/slydst:0.1.5": *

#show: slides.with(
  title: "Slydst: Slides in Typst",
  subtitle: "A Simple Package",
  authors: "Gaspard Lambrechts",
)

#title()

#show raw: set block(fill: silver.lighten(65%), width: 100%, inset: 1em)
#show ref: set text(fill: default-color)

== Outline

#outline()

= Usage

== Setup

To start, just use the following preamble.

```typst
#import "@preview/slydst:0.1.5": *

#show: slides.with(
  title: "Insert your title here",
  subtitle: none,
  date: none,
  authors: (),
  layout: "medium",
  ratio: 4/3,
  color: none,
)

Insert your content here.
```

== Content

- *Level-one headings* correspond to new sections.
- *Level-two headings* correspond to new slides.

```typst
#title()

== Outline

#outline()

= First section

== First slide

#figure(
    image("figure.png", width: 60%),
    caption: "Caption",
)
```

...and longer slides continue on the next page.

=== Subsubtitles

Note that level-three headings do not break pages.

== Subslides

```typst
- Write slides in Typst.
- Title them with headings.
#pause
- Reveal them step by step.
- Hidden content keeps its place.
#pause
- So nothing moves.
```

- Write slides in Typst.
- Title them with headings.
#pause
- Reveal them step by step.
- Hidden content keeps its place.
#pause
- So nothing moves.

= Components

== Theorems and references

#definition(title: "Conditional probability")[
  For events $A$ and $B$ with $P(B) > 0$, $P(A | B) = P(A inter B) \/ P(B)$.
] <conditional>

#v(1em)

#theorem(title: "Bayes", fill-header: rgb("#f3d9c4"))[
  For events $A$ and $B$ with $P(A) > 0$ and $P(B) > 0$,
  $ P(A | B) = (P(B | A) thin P(A)) / P(B). $
] <bayes>

_Proof._ By @conditional, $P(A | B) thin P(B) = P(A inter B) = P(B | A) thin P(A)$, and
dividing by $P(B)$ gives the result. #h(1fr) $square$

#v(1em)

#remark[
  @bayes turns the prior $P(A)$ into the posterior $P(A | B)$.
]

= Summary

== Summary

- Slydst provides simple slides.
- Slides are named according to the headings.
- Subslides and some components are available.

#standout[Questions?]
