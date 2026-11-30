defmodule Poney.Model.Entity do
  @moduledoc """
  A part of the software (§5.1): a person, a system, a service, a database…
  `kind` is a core kind such as `"service"`, or an extension's, such as
  `"ownership/team"`. `parent` names the entity it is inside, and
  `repository` the repository its code is in (default: its parent's).

  A `"class"`, an `"interface"` or an `"enumeration"` can list its
  `attributes` and `operations` (UML); an enumeration its `literals`; a
  class can be `abstract`.
  """

  use Poney.Struct,
    fields: [
      id: :value,
      kind: :value,
      name: :value,
      summary: :value,
      description: :value,
      parent: :value,
      repository: :value,
      technology: :value,
      tags: :value,
      source_refs: {:list, Poney.Model.SourceRef},
      abstract: :value,
      attributes: {:list, Poney.Model.Attribute},
      operations: {:list, Poney.Model.Operation},
      literals: :value,
      metadata: :value,
      ext: :value
    ]

  @type t :: %__MODULE__{
          id: String.t(),
          kind: String.t(),
          name: String.t(),
          summary: String.t(),
          description: String.t() | nil,
          parent: String.t() | nil,
          repository: String.t() | nil,
          technology: String.t() | nil,
          tags: [String.t()],
          source_refs: [Poney.Model.SourceRef.t()],
          abstract: boolean() | nil,
          attributes: [Poney.Model.Attribute.t()] | nil,
          operations: [Poney.Model.Operation.t()] | nil,
          literals: [String.t()] | nil,
          metadata: %{optional(String.t()) => String.t() | number() | boolean()},
          ext: %{optional(String.t()) => term()}
        }
end
