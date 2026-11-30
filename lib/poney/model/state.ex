defmodule Poney.Model.State do
  @moduledoc """
  A state of a state machine: `kind` is `"initial"`, `"state"`, `"final"`
  or `"choice"` (UML's choice pseudostate). `parent` names the composite
  state it is inside.
  """

  use Poney.Struct,
    fields: [
      id: :value,
      kind: :value,
      name: :value,
      description: :value,
      parent: :value,
      entry_actions: :value,
      exit_actions: :value,
      outcome: :value
    ]

  @type t :: %__MODULE__{
          id: String.t(),
          kind: String.t(),
          name: String.t(),
          description: String.t() | nil,
          parent: String.t() | nil,
          entry_actions: [String.t()],
          exit_actions: [String.t()],
          outcome: String.t()
        }
end
