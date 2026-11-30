defmodule Poney.Project.Repository do
  @moduledoc """
  A repository the system's code is in (§3.2): `id` names it in the
  `repository` member of entities, source references, code blocks and
  proof; `url` is its address, such as a Git URL.
  """

  use Poney.Struct,
    fields: [
      id: :value,
      url: :value,
      description: :value
    ]

  @type t :: %__MODULE__{
          id: String.t(),
          url: String.t() | nil,
          description: String.t() | nil
        }
end
