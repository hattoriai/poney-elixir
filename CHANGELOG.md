# Changelog

All notable changes to Poney for Elixir are documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and the library follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).
The Poney format has its own version (`Poney.format_version/0`).

## [0.4.0] - 2026-12-21

The library reads and writes the Poney format 0.5.0, from the specification
of Poney v0.8.0.

### Added

- A change, and a design with a base, hold the system before the change as
  a model of its own: `Poney.Walkthrough`'s `before`, a `Poney.Model`. The
  states of new, changed and removed elements follow from the two models;
  marks are optional, and add a note.
- The model before a change follows the rules of a model (R1 to R10, R15,
  R17, R19), with paths under `walkthroughs.<i>.before`. A view names
  elements of the model or of a walkthrough's `before`.
- The new parts of rules R13 and R14: a change, and a design with a base,
  have `before`; a tour and a design of a new system have none; a mark
  agrees with the two models (`new` is not in `before`, `removed` is not in
  the model, `changed` is in both).
- Rule R20: a relationship, data relation, data flow, activity flow,
  transition or message that is in `before` and in the model joins the same
  two elements in both.

### Changed

- `Poney.format_version/0` is `"0.5.0"`. A document of format 0.4.0 is
  upgraded when it is read, as the specification says: each change, and
  each design with a base, gets `before` from the model, its marks and what
  `removed` held; each mark gets the state that the two models give; and
  the views that drew the removed entities list them.
- A design whose `source.base` is empty is a design of a new system, as in
  Poney's reference reader.
- `mix poney.spec` copies the specification from Poney `v0.8.0`.

### Removed

- A walkthrough's `removed`, with `Poney.Walkthrough.Removed` and
  `Poney.Walkthrough.RemovedTransition`: `before` holds the removed
  elements.

## [0.3.0] - 2026-12-16

The library reads and writes the Poney format 0.4.0, from the specification
of Poney v0.7.0.

### Added

- Design walkthroughs: walkthrough kind `design`, which explains a change
  before its code exists. A design lists the `options` it considered and did
  not choose (`Poney.Walkthrough.Option`).
- A change names the design it builds in `source.design`: the id of a
  walkthrough in the same document, or `"<file>#<id>"`.
- The new parts of rule R14: a design with a base (`source.base`) has
  `story.before` and `story.after`; a design with no base (a new system) has
  no marks and removes nothing; a design's code has no diff; only a design
  has options, and an option's view exists; only a change names a design, and
  a design in the same document is a design.
- The example `kestrel-gift-cards.poney` is in the tests.

### Changed

- `Poney.format_version/0` is `"0.4.0"`. A document of format 0.3.0 is
  upgraded when it is read by changing its version only.
- `mix poney.spec` copies the specification from Poney `v0.7.0`, and the
  example `kestrel-gift-cards.poney` too.

## [0.2.0] - 2026-11-30

The library reads and writes the Poney format 0.3.0, from the specification
of Poney v0.6.0.

### Added

- Class diagrams (UML): entity kinds `class` and `enumeration`; an entity's
  `abstract`, `attributes` (`Poney.Model.Attribute`), `operations`
  (`Poney.Model.Operation`) and `literals`; relationship kinds `extends`,
  `association`, `aggregation` and `composition`, with a `multiplicity`
  (`Poney.Model.Multiplicity`); the view `Poney.View.Class`.
- Entity kinds `mobile-app` and `desktop-app`.
- Systems in several repositories: `project.repositories`
  (`Poney.Project.Repository`), and a `repository` on entities, code blocks
  and proof.
- Timelines: the behavior `Poney.Model.Timeline`, with items, events and
  ticks, and the view `Poney.View.Timeline`.
- Deployment: entity kind `deployment-node`, relationship kind
  `deployed-on`, and the view `Poney.View.Deployment`.
- State machines: composite states (a state's `parent`), `choice` states,
  `exit_actions`, and a machine's `enumeration`.
- Sequence fragments `break` and `critical`.
- Figures in a map: `lanes` (`Poney.View.Lane`), `groups`, `steps`,
  `details`, and `layout.lines`.
- Every view has `scope`, `notes` and `legend` (`Poney.View.LegendEntry`).
- Presentation overrides `badge` and `line`.
- The rules R15 to R19, and the new parts of R9 and R11.

### Changed

- `Poney.format_version/0` is `"0.3.0"`. A document of format 0.1.0 or
  0.2.0 is upgraded when it is read; a 0.2.0 document only changes its
  version.
- An entity kind with a default style (every core kind) no longer gets the
  W1 warning when `presentation.kinds` has no style for it, as in Poney's
  reference reader. An extension's kind with no style still does.
- `mix poney.spec` copies the specification from Poney `v0.6.0`.
- The package description on Hex says the library writes documents too.

## [0.1.0] - 2026-11-26

### Added

- `Poney.read/1` and `Poney.read!/1`: a conforming reader of the Poney
  format 0.2.0. It upgrades 0.1.0 documents, checks the shape against the
  format's published JSON Schema (a member the format does not know is an
  error), makes the canonical form, and applies rules R1–R14, W1 and the
  extension rules of §8.4.
- `Poney.check/1`: every issue, errors and warnings, each with its path and
  often a hint.
- `Poney.canonical/1`: the canonical form as JSON.
- `Poney.write/1`, `Poney.write!/1` and `Poney.to_json/1`: a document back
  to `.poney` text, checked first; indented, members in the format's order,
  data of unknown extensions kept.
- Structs for the whole document: `Poney.Document`, the model
  (`Poney.Model.*`), the views (`Poney.View.*`), the walkthroughs and their
  scenes (`Poney.Walkthrough.*`, `Poney.Scene.*`) and the presentation.
- `Poney.Ref`: refs such as `"entity:order-service"`, read and written.
- `mix poney.spec`: copies the schema, the conformance suite and the examples
  from a tagged release of Poney (now `v0.3.1`).
