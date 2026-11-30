defmodule Poney.Project do
  @moduledoc """
  What a document describes (§3.2). `default_view` is the id of the view to open first.

  `repository` is where the document's own code is. A system's code can be
  in several repositories: `repositories` lists them, and entities, source
  references, code blocks and proof name one by its id.
  """

  use Poney.Struct,
    fields: [
      id: :value,
      name: :value,
      description: :value,
      repository: :value,
      repositories: {:list, Poney.Project.Repository},
      default_view: :value
    ]

  @type t :: %__MODULE__{
          id: String.t(),
          name: String.t(),
          description: String.t(),
          repository: String.t() | nil,
          repositories: [Poney.Project.Repository.t()],
          default_view: String.t() | nil
        }
end
