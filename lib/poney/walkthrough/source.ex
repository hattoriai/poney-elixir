defmodule Poney.Walkthrough.Source do
  @moduledoc """
  Where a change, a tour or a design comes from: a merge request, a commit, a
  repository. A change can name the design it builds, in `design`: the id of a
  walkthrough in the same document, or `"<file>#<id>"`.
  """

  use Poney.Struct,
    fields: [
      kind: :value,
      ref: :value,
      head: :value,
      url: :value,
      repository: :value,
      base: :value,
      design: :value,
      author: :value,
      files: :value,
      added: :value,
      removed: :value
    ]

  @type t :: %__MODULE__{
          kind: String.t(),
          ref: String.t() | nil,
          head: String.t() | nil,
          url: String.t() | nil,
          repository: String.t() | nil,
          base: String.t() | nil,
          design: String.t() | nil,
          author: String.t() | nil,
          files: non_neg_integer() | nil,
          added: non_neg_integer() | nil,
          removed: non_neg_integer() | nil
        }
end
