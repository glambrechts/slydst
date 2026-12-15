# Slydst

Create simple static slides with Typst.

Slydst allows the creation of slides using Typst headings.
This simplicity comes at the expense of dynamic content such as subslide animations.
For more complete and complex slides functionalities, see other tools such as Polylux.

See the [preview](#example) below.

## Quick start

Just use the following command.

```bash
typst init @preview/slydst directory
```

Or [select the Slydst template](https://typst.app/universe/package/slydst) in the Typst app.

## Usage

To start, just use the following preamble (only the title is required).

```typst
#import "@preview/slydst:0.1.5": *

#show: slides.with(
  title: "Slydst: Slides with Typst",
  subtitle: none,
  date: none,
  authors: ("Gaspard Lambrechts",),
  layout: "medium",
  ratio: 4/3,
  title-color: none,
  subslide-numbering: none,
)

Insert your content here.
```

Then, insert your content.
- **Level-one headings** corresponds to new sections.
- **Level-two headings** corresponds to new slides.
- Blank space can be filled with **vertical spaces** like `#v(1fr)`.

```typst
== Outline

#outline()

= First section

== First slide

#figure(image("figure.png", width: 60%), caption: "Caption")

#v(1fr)

#lorem(20)
```

## Title page

Alternatively, you can omit the title argument and write your own title page.
Note that the subtitle, date and authors arguments will be ignored in that case.

```typst
#show: slides.with(
  layout: "medium",
)

#align(center + horizon)[
  #text(2em, default-color)[*Slydst: Slides in Typst*]
]

Insert your content here.
```

We advise the use of the `title-slide` function that ensures a proper centering and no page numbering.

```typst
#show: slides

#title-slide[
  #text(2em, default-color)[*Slydst: Slides in Typst*]
]

Insert your content here.
```

## Components

Definitions, theorems, lemmas, corollaries and algorithms boxes are also available.

```typst
#definition(title: "An interesting definition")[
  #lorem(20)
]
```

## Subslides

A slide can be revealed step by step with `pause`.
The content after a pause is hidden, such that the layout is the same on all subslides.

```typst
== Slide

First point.
#pause()

- Second point.
#pause()
- Third point with a *late #pause() ending*.
```

Content can also be shown on given subslides only.
With `uncover`, the content takes space when it is hidden, with `only`, it does not.
Subslides are given as an integer, an array or a string such as `"2-"`, `"-3"` or `"1, 3-4"`.

```typst
#uncover("2-")[Visible from the second subslide.]
#only(1)[Only exists on the first subslide.]
```

Subslides share the same slide number, their counters (figures, equations, definitions, etc.) are only increased once and their labels can be referenced as usual.
Custom counters can be given in the `counters` argument of `slides`.
Use `subslides: false` to only keep the last subslide of each slide, for handouts.

Some limitations apply.
- When a slide with subslides overflows on several pages, each subslide is only made of the pages that it changes. In this case, the pages are broken by Slydst instead of Typst, such that a page is the same each time it is repeated: between top-level elements, between the words of a paragraph, or inside a list item (between the items of its nested lists, between its paragraphs or between the words of a paragraph). The same holds with `subslides: false`, such that the pages are those of the completed subslides. The breaks can differ slightly from those of the same slide without `pause`, `uncover` or `only`: no word is hyphenated at the end of a page, and tables, code blocks and breakable blocks are moved to the next page instead of being broken.
- These functions can be used inside most elements (blocks, boxes, lists, grids, tables, figures, etc.) but not inside the output of a function that returns contextual content, nor inside nested math functions.

## Documentation

### `slides`

- `content`: `content` - content of the presentation
- `title`: `str` - title (required)
- `subtitle`: `str` - subtitle
- `date`: `str` - date
- `authors`: `array` of `content` or `content` - list of authors or author content
- `layout`: `str in ("small", "medium", "large")` - layout selection
- `ratio`: `float` or `ratio` or `int` - width to height ratio
- `title-color`: `color` or `gradient` - color of title and headings
- `subslide-numbering:`: `none`or `str` - numbering of subslides,
- `subslides`: `bool` - whether to show all subslides or only the last one of each slide
- `counters`: `array` of `counter` - additional counters to freeze during subslides

### `pause`

No argument, the content after the pause is hidden until the next subslide.

### `uncover`, `only`

- `when`: `int` or `array` or `str` - subslides on which the content is shown
- `body`: `content` - content to show

### `title-slide`

- `content`: `content` - content of the slide

### `definition`, `theorem`, `lemma`, `corollary`, `algorithm`

- `content`: `content` - content of the block
- `title`: `str` - title of the block
- `fill-header`: `color` - color of the header (inferred if only `fill-body` is specified)
- `fill-body`: `color` - color of the body (inferred if only `fill-header` is specified)
- `radius`: `length` - radius of the corners of the block

## Example

<kbd><img src="svg/example-01.svg" width="300"></kbd> <kbd><img src="svg/example-02.svg" width="300"></kbd> <kbd><img src="svg/example-03.svg" width="300"></kbd> <kbd><img src="svg/example-04.svg" width="300"></kbd> <kbd><img src="svg/example-05.svg" width="300"></kbd> <kbd><img src="svg/example-06.svg" width="300"></kbd> <kbd><img src="svg/example-07.svg" width="300"></kbd> <kbd><img src="svg/example-08.svg" width="300"></kbd> <kbd><img src="svg/example-09.svg" width="300"></kbd> <kbd><img src="svg/example-10.svg" width="300"></kbd>
