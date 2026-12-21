defmodule Poney.Rules do
  @moduledoc false

  # The rules JSON Schema cannot say (§9.2, §8.4), on a canonical document:
  # identifiers are unique, every reference names something that exists,
  # behaviors are well formed, walkthroughs point at real elements, and
  # extensions are declared. Errors make the document invalid; W1 and
  # unknown optional extensions are warnings.
  #
  # A change has two models: the document's, and the walkthrough's "before".
  # The rules of a model apply to each (R13), and a view names elements of
  # either.
  #
  # This reader knows no extension: a required one makes the document
  # invalid, an optional one is kept and reported (§8.4).

  alias Poney.{Issue, Ref}

  @core_entity_kinds ~w(person system web-app mobile-app desktop-app service gateway database
                        cache message-broker external component interface library class
                        enumeration deployment-node)
  @core_relationship_kinds ~w(uses calls reads writes reads-writes publishes subscribes
                              depends-on implements extends association aggregation
                              composition deployed-on)
  @classifiers ~w(class interface enumeration)
  @associations ~w(association aggregation composition)

  # The kinds with a default style (§7): the published default presentation.
  @styled_by_default Poney.Schema.schema()
                     |> get_in(["definitions", "PoneyDocument", "properties", "presentation"])
                     |> Map.fetch!("default")
                     |> Map.fetch!("kinds")
                     |> Map.keys()

  @spec check(map()) :: [Issue.t()]
  def check(doc) do
    models = models(doc)
    index = union(models)

    Enum.flat_map(models, &model/1) ++
      Enum.flat_map(
        [
          &unique_views/2,
          &repositories/2,
          &views/2,
          &walkthroughs/2,
          &default_view/2,
          &styles/2,
          &extensions/2
        ],
        & &1.(doc, index)
      )
  end

  # The rules of one model, at its path: the document's, or a walkthrough's
  # "before" (R13).
  defp model(index) do
    [
      &unique/2,
      &entities/2,
      &relationships/2,
      &model_repositories/2,
      &data_types/2,
      &data_relations/2,
      &data_flows/2,
      &behaviors/2,
      &use_cases/2
    ]
    |> Enum.flat_map(& &1.(index.model, index))
  end

  # ── Index ───────────────────────────────────────────────────────────────

  @elements [
    :entities,
    :relationships,
    :data_types,
    :data_relations,
    :data_flows,
    :behaviors,
    :use_cases
  ]

  # The model, and the model before each change, each with its path.
  defp models(doc) do
    befores =
      for {%{"before" => before}, i} when is_map(before) <- Enum.with_index(doc["walkthroughs"]),
          do: index(before, ["walkthroughs", i, "before"], doc)

    [index(doc["model"], ["model"], doc) | befores]
  end

  defp index(m, at, doc) do
    by_id = &Map.new(&1, fn item -> {item["id"], item} end)

    %{
      model: m,
      at: at,
      entities: by_id.(m["entities"]),
      relationships: by_id.(m["relationships"]),
      data_types: by_id.(m["dataTypes"]),
      data_relations: by_id.(m["dataRelations"]),
      data_flows: by_id.(m["dataFlows"]),
      behaviors: by_id.(m["behaviors"]),
      use_cases: by_id.(m["useCases"]),
      views: by_id.(doc["views"]),
      repositories: MapSet.new(doc["project"]["repositories"], & &1["id"])
    }
  end

  # The elements of every model, for the views (R11): a view names elements
  # of the model or of a walkthrough's "before", as each mode draws what its
  # model has. An element in several models is the first one's.
  defp union(models) do
    models
    |> Enum.reduce(fn index, acc ->
      Map.merge(acc, Map.take(index, @elements), fn _key, first, later ->
        Map.merge(later, first)
      end)
    end)
    |> Map.put(:models, models)
  end

  # Every version of an entity, one from each model that has it.
  defp versions(index, id),
    do: for(i <- index.models, Map.has_key?(i.entities, id), do: i.entities[id])

  # Every message of an interaction, in fragments too.
  defp messages(steps) do
    Enum.flat_map(steps, fn
      %{"type" => "message"} = m ->
        [m]

      %{"type" => "fragment", "branches" => branches} ->
        Enum.flat_map(branches, &messages(&1["steps"]))
    end)
  end

  defp fragments(steps) do
    Enum.flat_map(steps, fn
      %{"type" => "fragment", "branches" => branches} = f ->
        [f | Enum.flat_map(branches, &fragments(&1["steps"]))]

      _ ->
        []
    end)
  end

  defp behavior(index, id, kind) do
    case index.behaviors[id] do
      %{"kind" => ^kind} = b -> b
      _ -> nil
    end
  end

  # True when a ref names an element of the document.
  defp exists?(%Ref{kind: :entity, id: id}, i), do: Map.has_key?(i.entities, id)
  defp exists?(%Ref{kind: :relationship, id: id}, i), do: Map.has_key?(i.relationships, id)
  defp exists?(%Ref{kind: :data_relation, id: id}, i), do: Map.has_key?(i.data_relations, id)
  defp exists?(%Ref{kind: :data_flow, id: id}, i), do: Map.has_key?(i.data_flows, id)
  defp exists?(%Ref{kind: :use_case, id: id}, i), do: Map.has_key?(i.use_cases, id)
  defp exists?(%Ref{kind: :behavior, id: id}, i), do: Map.has_key?(i.behaviors, id)

  defp exists?(%Ref{kind: :data_type, id: id, field: field}, i) do
    case i.data_types[id] do
      nil -> false
      d -> is_nil(field) or Enum.any?(d["fields"], &(&1["name"] == field))
    end
  end

  defp exists?(%Ref{kind: :message, behavior: b, id: id}, i),
    do: in_interaction?(i, b, id, &messages/1)

  defp exists?(%Ref{kind: :fragment, behavior: b, id: id}, i),
    do: in_interaction?(i, b, id, &fragments/1)

  defp exists?(%Ref{kind: :activity_node, behavior: b, id: id}, i),
    do: has_id?(behavior(i, b, "activity"), "nodes", id)

  defp exists?(%Ref{kind: :activity_flow, behavior: b, id: id}, i),
    do: has_id?(behavior(i, b, "activity"), "flows", id)

  defp exists?(%Ref{kind: :state, behavior: b, id: id}, i),
    do: has_id?(behavior(i, b, "state-machine"), "states", id)

  defp exists?(%Ref{kind: :transition, behavior: b, id: id}, i),
    do: has_id?(behavior(i, b, "state-machine"), "transitions", id)

  defp exists?(%Ref{kind: :group, view: v, id: id}, i) do
    case i.views[v] do
      %{"type" => "architecture", "groups" => groups} -> Enum.any?(groups, &(&1["id"] == id))
      %{"type" => "dependency", "layers" => layers} -> Enum.any?(layers, &(&1["id"] == id))
      _ -> false
    end
  end

  defp in_interaction?(index, b, id, steps_of) do
    case behavior(index, b, "interaction") do
      nil -> false
      interaction -> interaction["steps"] |> steps_of.() |> Enum.any?(&(&1["id"] == id))
    end
  end

  defp has_id?(nil, _key, _id), do: false
  defp has_id?(behavior, key, id), do: Enum.any?(behavior[key], &(&1["id"] == id))

  # ── R1: identifiers are unique ──────────────────────────────────────────

  @collections ~w(entities relationships dataTypes dataRelations dataFlows behaviors useCases)

  defp unique(m, index),
    do: Enum.flat_map(@collections, &duplicates(m[&1], index.at ++ [&1]))

  defp unique_views(doc, _index), do: duplicates(doc["views"], ["views"])

  defp duplicates(items, path),
    do: repeated(ids_at(items, path), &~s(Duplicate id "#{&1}"))

  defp ids_at(items, path), do: Enum.with_index(items, &{&1["id"], path ++ [&2, "id"]})

  # Each id used again after its first use, as an error at its path.
  defp repeated(ids, message) do
    ids
    |> Enum.reduce({MapSet.new(), []}, fn {id, at}, {seen, issues} ->
      if MapSet.member?(seen, id),
        do: {seen, [Issue.error(Issue.path(at), message.(id)) | issues]},
        else: {MapSet.put(seen, id), issues}
    end)
    |> elem(1)
    |> Enum.reverse()
  end

  # ── References into the model ───────────────────────────────────────────

  defp entity(index, id, path) do
    if is_nil(id) or Map.has_key?(index.entities, id),
      do: [],
      else: [unknown(path, "entity", id, Map.keys(index.entities), add_to(index, "entity"))]
  end

  defp data_type(index, id, path) do
    if is_nil(id) or Map.has_key?(index.data_types, id),
      do: [],
      else: [
        unknown(path, "data type", id, Map.keys(index.data_types), add_to(index, "data type"))
      ]
  end

  defp relationship(index, id, path) do
    if is_nil(id) or Map.has_key?(index.relationships, id),
      do: [],
      else: [
        unknown(
          path,
          "relationship",
          id,
          Map.keys(index.relationships),
          add_to(index, "relationship")
        )
      ]
  end

  # "entity to model.entities", or to the model before a change.
  defp add_to(index, "entity"), do: "entity to #{Issue.path(index.at)}.entities"
  defp add_to(index, "data type"), do: "data type to #{Issue.path(index.at)}.dataTypes"
  defp add_to(index, "relationship"), do: "relationship to #{Issue.path(index.at)}.relationships"

  defp unknown(path, what, id, candidates, add) do
    Issue.error(Issue.path(path), ~s(Unknown #{what} "#{id}"), did_you_mean(id, candidates, add))
  end

  defp each(list, path, fun) do
    list |> Enum.with_index() |> Enum.flat_map(fn {item, i} -> fun.(item, path ++ [i]) end)
  end

  # ── R2: entities ────────────────────────────────────────────────────────

  defp entities(m, index) do
    each(m["entities"], index.at ++ ["entities"], fn e, path ->
      entity(index, e["parent"], path ++ ["parent"]) ++
        cycle(e, index, path) ++ members_of(e, path) ++ node_parent(e, index, path)
    end)
  end

  # R15: members belong to classes, interfaces and enumerations; literals
  # to enumerations; only a class is abstract.
  defp members_of(e, path) do
    kind = e["kind"]
    classifier? = kind in @classifiers

    [
      (not classifier? and (e["attributes"] || e["operations"])) &&
        Issue.error(
          Issue.path(path ++ [if(e["attributes"], do: "attributes", else: "operations")]),
          "A #{kind} has no attributes or operations",
          ~s(Only a "class", an "interface" or an "enumeration" has attributes and operations. Change the kind, or remove them.)
        ),
      e["literals"] && kind != "enumeration" &&
        Issue.error(
          Issue.path(path ++ ["literals"]),
          "A #{kind} has no literals",
          ~s(Only an "enumeration" has literals. Change the kind to "enumeration", or remove them.)
        ),
      (not is_nil(e["abstract"]) and kind != "class") &&
        Issue.error(
          Issue.path(path ++ ["abstract"]),
          "Only a class is abstract",
          ~s(Remove "abstract", or change the kind to "class".)
        )
    ]
    |> Enum.filter(&is_struct(&1, Issue))
  end

  # R19: a deployment node is inside a deployment node, or at the top.
  defp node_parent(%{"kind" => "deployment-node", "parent" => parent}, index, path)
       when is_binary(parent) do
    case index.entities[parent] do
      %{"kind" => kind} when kind != "deployment-node" ->
        [
          Issue.error(
            Issue.path(path ++ ["parent"]),
            ~s(A deployment node is inside "#{parent}", which is not a deployment node),
            ~s(Put a deployment node inside another deployment node, or at the top. Say what runs on it with a "deployed-on" relationship.)
          )
        ]

      _ ->
        []
    end
  end

  defp node_parent(_entity, _index, _path), do: []

  defp node?(index, id), do: get_in(index.entities, [id, "kind"]) == "deployment-node"

  defp cycle(e, index, path),
    do: climb(index.entities[e["parent"]], MapSet.new([e["id"]]), index, path)

  defp climb(nil, _seen, _index, _path), do: []

  defp climb(cursor, seen, index, path) do
    if MapSet.member?(seen, cursor["id"]),
      do: [
        Issue.error(
          Issue.path(path ++ ["parent"]),
          ~s(Containment cycle through "#{cursor["id"]}")
        )
      ],
      else: climb(index.entities[cursor["parent"]], MapSet.put(seen, cursor["id"]), index, path)
  end

  # ── R3–R6: relationships and data ───────────────────────────────────────

  defp relationships(m, index) do
    each(m["relationships"], index.at ++ ["relationships"], fn r, path ->
      entity(index, r["source"], path ++ ["source"]) ++
        entity(index, r["target"], path ++ ["target"]) ++
        each(r["data"], path ++ ["data"], &data_type(index, &1, &2)) ++
        multiplicity(r, path) ++ deployed_on(r, index, path)
    end)
  end

  # R15: only the ends of an association have a multiplicity.
  defp multiplicity(%{"multiplicity" => m, "kind" => kind}, path)
       when not is_nil(m) and kind not in @associations do
    [
      Issue.error(
        Issue.path(path ++ ["multiplicity"]),
        ~s(A "#{kind}" relationship has no multiplicity),
        ~s(Only an "association", "aggregation" or "composition" has a multiplicity at its ends.)
      )
    ]
  end

  defp multiplicity(_relationship, _path), do: []

  # R19: "deployed-on" runs from what runs on a node to the node.
  defp deployed_on(%{"kind" => "deployed-on"} = r, index, path) do
    source =
      if node?(index, r["source"]),
        do: [
          Issue.error(
            Issue.path(path ++ ["source"]),
            ~s("#{r["source"]}" is a deployment node),
            ~s(A node goes inside another with "parent". "deployed-on" starts at what runs on a node.)
          )
        ],
        else: []

    target =
      if Map.has_key?(index.entities, r["target"]) and not node?(index, r["target"]),
        do: [
          Issue.error(
            Issue.path(path ++ ["target"]),
            ~s("#{r["target"]}" is not a deployment node),
            ~s(Point "deployed-on" at an entity of kind "deployment-node".)
          )
        ],
        else: []

    source ++ target
  end

  defp deployed_on(_relationship, _index, _path), do: []

  # ── R16: repositories ───────────────────────────────────────────────────

  defp repositories(doc, index) do
    listed = doc["project"]["repositories"]

    duplicates =
      repeated(ids_at(listed, ["project", "repositories"]), &~s(Duplicate repository "#{&1}"))

    repo = repo(index)

    duplicates ++
      each(doc["walkthroughs"], ["walkthroughs"], fn w, at ->
        each(w["scenes"], at ++ ["scenes"], fn s, at ->
          each(s["code"], at ++ ["code"], repo) ++ each(s["proof"], at ++ ["proof"], repo)
        end)
      end)
  end

  defp model_repositories(m, index) do
    repo = repo(index)

    each(m["entities"], index.at ++ ["entities"], fn e, at ->
      repo.(e, at) ++ each(e["sourceRefs"], at ++ ["sourceRefs"], repo)
    end) ++
      each(m["dataTypes"], index.at ++ ["dataTypes"], fn t, at ->
        each(t["sourceRefs"], at ++ ["sourceRefs"], repo)
      end)
  end

  defp repo(index),
    do: fn item, path ->
      repository(item["repository"], index.repositories, path ++ ["repository"])
    end

  defp repository(nil, _ids, _path), do: []

  defp repository(id, ids, path) do
    cond do
      MapSet.member?(ids, id) ->
        []

      MapSet.size(ids) == 0 ->
        [
          Issue.error(
            Issue.path(path),
            ~s(Unknown repository "#{id}"),
            ~s(List the repositories in "project.repositories" as { "id", "url" }, and name one by its id.)
          )
        ]

      true ->
        [unknown(path, "repository", id, ids, "repository to project.repositories")]
    end
  end

  defp data_types(m, index) do
    each(m["dataTypes"], index.at ++ ["dataTypes"], fn t, path ->
      entity(index, t["ownedBy"], path ++ ["ownedBy"]) ++
        entity(index, t["storedIn"], path ++ ["storedIn"]) ++ fields(t, index, path)
    end)
  end

  defp fields(t, index, path) do
    t["fields"]
    |> Enum.with_index()
    |> Enum.reduce({MapSet.new(), []}, fn {f, j}, {names, issues} ->
      at = path ++ ["fields", j]

      duplicate =
        if MapSet.member?(names, f["name"]),
          do: [Issue.error(Issue.path(at), ~s(Duplicate field "#{f["name"]}" in "#{t["id"]}"))],
          else: []

      {MapSet.put(names, f["name"]),
       issues ++ duplicate ++ foreign_key(f["references"], index, at)}
    end)
    |> elem(1)
  end

  defp foreign_key(nil, _index, _path), do: []

  defp foreign_key(%{"dataType" => type, "field" => field}, index, path) do
    case index.data_types[type] do
      nil ->
        [Issue.error(Issue.path(path ++ ["references"]), ~s(Unknown data type "#{type}"))]

      target ->
        if Enum.any?(target["fields"], &(&1["name"] == field)),
          do: [],
          else: [
            Issue.error(Issue.path(path ++ ["references"]), ~s("#{type}" has no field "#{field}"))
          ]
    end
  end

  defp data_relations(m, index) do
    each(m["dataRelations"], index.at ++ ["dataRelations"], fn r, path ->
      via =
        with via when via not in [nil, ""] <- r["via"],
             false <- Enum.any?([r["from"], r["to"]], &has_field?(index, &1, via)) do
          [Issue.error(Issue.path(path ++ ["via"]), ~s(Neither end has field "#{via}"))]
        else
          _ -> []
        end

      data_type(index, r["from"], path ++ ["from"]) ++
        data_type(index, r["to"], path ++ ["to"]) ++ via
    end)
  end

  defp has_field?(index, type, field) do
    case index.data_types[type] do
      nil -> false
      t -> Enum.any?(t["fields"], &(&1["name"] == field))
    end
  end

  defp data_flows(m, index) do
    each(m["dataFlows"], index.at ++ ["dataFlows"], fn f, path ->
      entity(index, f["source"], path ++ ["source"]) ++
        entity(index, f["target"], path ++ ["target"]) ++
        relationship(index, f["via"], path ++ ["via"]) ++
        each(f["data"], path ++ ["data"], &data_type(index, &1, &2))
    end)
  end

  # ── R7–R9: behaviors ────────────────────────────────────────────────────

  defp behaviors(m, index) do
    each(m["behaviors"], index.at ++ ["behaviors"], fn b, path ->
      behavior_rules(b, index, path)
    end)
  end

  defp behavior_rules(%{"kind" => "interaction"} = b, index, path) do
    participants = b["participants"]

    party = {MapSet.new(participants), Enum.join(participants, ", ")}
    {issues, _ids} = steps(b["steps"], path ++ ["steps"], party, index, MapSet.new())

    each(participants, path ++ ["participants"], &entity(index, &1, &2)) ++ issues
  end

  defp behavior_rules(%{"kind" => "activity"} = b, index, path) do
    nodes = MapSet.new(b["nodes"], & &1["id"])

    duplicates(b["nodes"], path ++ ["nodes"]) ++
      each(
        b["nodes"],
        path ++ ["nodes"],
        &entity(index, &1["performedBy"], &2 ++ ["performedBy"])
      ) ++
      exactly_one_initial(b["nodes"], path ++ ["nodes"], "A process needs exactly one start node") ++
      each(b["flows"], path ++ ["flows"], fn f, at ->
        ends(f, nodes, at, "node")
      end)
  end

  defp behavior_rules(%{"kind" => "state-machine"} = b, index, path) do
    states = MapSet.new(b["states"], & &1["id"])
    by_id = Map.new(b["states"], &{&1["id"], &1})

    top_initials =
      Enum.count(
        b["states"],
        &(&1["kind"] == "initial" and not Map.has_key?(by_id, &1["parent"]))
      )

    data_type(index, b["subject"], path ++ ["subject"]) ++
      entity(index, b["owner"], path ++ ["owner"]) ++
      enumeration(index, b["enumeration"], path ++ ["enumeration"]) ++
      duplicates(b["states"], path ++ ["states"]) ++
      if(top_initials == 1,
        do: [],
        else: [
          Issue.error(
            Issue.path(path ++ ["states"]),
            "A state machine needs exactly one initial state at its top level"
          )
        ]
      ) ++
      each(b["states"], path ++ ["states"], &state_parent(&1, b, by_id, &2)) ++
      each(b["states"], path ++ ["states"], &choice(&1, b, &2)) ++
      each(b["transitions"], path ++ ["transitions"], fn t, at ->
        ends(t, states, at, "state") ++ entity(index, t["triggeredBy"], at ++ ["triggeredBy"])
      end)
  end

  defp behavior_rules(%{"kind" => "timeline"} = b, index, path) do
    items = Map.new(b["items"], &{&1["id"], &1})

    duplicates(b["items"], path ++ ["items"]) ++
      each(b["items"], path ++ ["items"], fn t, at ->
        entity(index, t["entity"], at ++ ["entity"]) ++
          item_span(t, at) ++
          each(t["events"], at ++ ["events"], &event(&1, t, &2)) ++
          item_parent(t, items, at)
      end)
  end

  # A state machine's enumeration is an entity of kind "enumeration" (R15).
  defp enumeration(index, id, path) do
    case index.entities[id] do
      nil ->
        entity(index, id, path)

      %{"kind" => "enumeration"} ->
        []

      _ ->
        [
          Issue.error(
            Issue.path(path),
            ~s("#{id}" is not an enumeration),
            ~s(Name an entity of kind "enumeration", or remove "enumeration".)
          )
        ]
    end
  end

  # R9: a state's parent is a composite state of the same machine, no
  # state is inside itself, and a composite state has one initial state.
  defp state_parent(s, _machine, _by_id, _path) when not is_map_key(s, "parent"), do: []

  defp state_parent(s, machine, by_id, path) do
    parent = s["parent"]
    at = Issue.path(path ++ ["parent"])

    case by_id[parent] do
      nil ->
        [
          Issue.error(
            at,
            ~s(Unknown state "#{parent}"),
            did_you_mean(parent, Map.keys(by_id), "state")
          )
        ]

      %{"kind" => kind} when kind != "state" ->
        [
          Issue.error(
            at,
            ~s("#{parent}" is #{if kind == "initial", do: "an", else: "a"} #{kind} state),
            ~s(Only a state of kind "state" can hold other states.)
          )
        ]

      _ ->
        inside_itself(s, by_id, at, "states") ++ second_initial(s, machine, path)
    end
  end

  defp second_initial(%{"kind" => "initial", "parent" => parent}, machine, path) do
    if Enum.count(machine["states"], &(&1["kind"] == "initial" and &1["parent"] == parent)) > 1,
      do: [
        Issue.error(
          Issue.path(path),
          ~s("#{parent}" has more than one initial state),
          "Keep one initial state inside each composite state."
        )
      ],
      else: []
  end

  defp second_initial(_state, _machine, _path), do: []

  # An item of a tree that its own parents lead back to. An item that only
  # leads into a cycle is not in it.
  defp inside_itself(item, by_id, at, what) do
    if inside?(item["parent"], item["id"], by_id, []),
      do: [
        Issue.error(
          at,
          ~s("#{item["id"]}" is inside itself),
          ~s(Remove one "parent" so the #{what} form a tree.)
        )
      ],
      else: []
  end

  defp inside?(nil, _id, _by_id, _seen), do: false
  defp inside?(id, id, _by_id, _seen), do: true

  defp inside?(cursor, id, by_id, seen) do
    if cursor in seen,
      do: false,
      else: inside?(get_in(by_id, [cursor, "parent"]), id, by_id, [cursor | seen])
  end

  defp choice(%{"kind" => "choice", "id" => id}, machine, path) do
    if Enum.any?(machine["transitions"], &(&1["from"] == id)),
      do: [],
      else: [
        Issue.error(
          Issue.path(path),
          ~s(The choice "#{id}" has no transition out),
          "Add a transition from it for each guard."
        )
      ]
  end

  defp choice(_state, _machine, _path), do: []

  # R17: an item ends after it starts, and an ongoing item has no end.
  defp item_span(t, path) do
    finish = t["end"]

    [
      (not is_nil(finish) and finish < t["start"]) &&
        Issue.error(
          Issue.path(path ++ ["end"]),
          ~s("#{t["id"]}" ends before it starts),
          ~s(Make "end" #{number(t["start"])} or more, or remove it for a milestone.)
        ),
      (t["ongoing"] == true and not is_nil(finish)) &&
        Issue.error(
          Issue.path(path ++ ["ongoing"]),
          ~s("#{t["id"]}" is ongoing and has an end),
          ~s(Remove "end" for an item that has not ended, or remove "ongoing".)
        )
    ]
    |> Enum.filter(&is_struct(&1, Issue))
  end

  # R17: an event is within its item, and a scene comes with its walkthrough.
  defp event(ev, t, path) do
    {start, finish} = {t["start"], t["end"]}

    outside =
      if ev["at"] < start or (not is_nil(finish) and ev["at"] > finish),
        do: [
          Issue.error(
            Issue.path(path ++ ["at"]),
            ~s(An event of "#{t["id"]}" is outside it),
            if(is_nil(finish),
              do: "Give it a time of #{number(start)} or more.",
              else: "Give it a time from #{number(start)} to #{number(finish)}."
            )
          )
        ],
        else: []

    scene =
      if not is_nil(ev["scene"]) and is_nil(ev["walkthrough"]),
        do: [
          Issue.error(
            Issue.path(path ++ ["scene"]),
            "A scene without its walkthrough",
            ~s(Name the walkthrough the scene is in, in "walkthrough".)
          )
        ],
        else: []

    outside ++ scene
  end

  defp item_parent(t, _items, _path) when not is_map_key(t, "parent"), do: []

  defp item_parent(t, items, path) do
    at = Issue.path(path ++ ["parent"])

    if Map.has_key?(items, t["parent"]),
      do: inside_itself(t, items, at, "items"),
      else: [
        Issue.error(
          at,
          ~s(Unknown item "#{t["parent"]}"),
          did_you_mean(t["parent"], Map.keys(items), "item")
        )
      ]
  end

  # A number as JavaScript writes it: 3.0 is 3.
  defp number(n) when is_float(n) and n == trunc(n), do: Integer.to_string(trunc(n))
  defp number(n), do: to_string(n)

  defp exactly_one_initial(items, path, message) do
    if Enum.count(items, &(&1["kind"] == "initial")) == 1,
      do: [],
      else: [Issue.error(Issue.path(path), message)]
  end

  defp ends(link, ids, path, what) do
    for end_ <- ["from", "to"], not MapSet.member?(ids, link[end_]) do
      id = link[end_]

      Issue.error(
        Issue.path(path ++ [end_]),
        ~s(Unknown #{what} "#{id}"),
        did_you_mean(id, ids, what)
      )
    end
  end

  # Steps in order, fragments within: ids are unique in the interaction,
  # and messages go between its participants (R7).
  defp steps(list, path, participants, index, ids) do
    list
    |> Enum.with_index()
    |> Enum.reduce({[], ids}, fn {s, j}, {issues, ids} ->
      at = path ++ [j]

      duplicate =
        if MapSet.member?(ids, s["id"]),
          do: [Issue.error(Issue.path(at ++ ["id"]), ~s(Duplicate step id "#{s["id"]}"))],
          else: []

      {found, ids} = step(s, at, participants, index, MapSet.put(ids, s["id"]))
      {issues ++ duplicate ++ found, ids}
    end)
  end

  defp step(%{"type" => "message"} = m, path, {participants, listed}, index, ids) do
    party =
      for {end_, verb} <- [{"from", "send from"}, {"to", "send to"}],
          not MapSet.member?(participants, m[end_]) do
        id = m[end_]

        Issue.error(
          Issue.path(path ++ [end_]),
          ~s("#{id}" is not a participant),
          ~s(Add "#{id}" to participants, or #{verb} one of: #{listed}.)
        )
      end

    {party ++
       relationship(index, m["relationship"], path ++ ["relationship"]) ++
       each(m["data"], path ++ ["data"], &data_type(index, &1, &2)), ids}
  end

  defp step(%{"type" => "fragment"} = f, path, participants, index, ids) do
    f["branches"]
    |> Enum.with_index()
    |> Enum.reduce({[], ids}, fn {branch, k}, {issues, ids} ->
      {found, ids} =
        steps(branch["steps"], path ++ ["branches", k, "steps"], participants, index, ids)

      {issues ++ found, ids}
    end)
  end

  # ── R10: use cases ──────────────────────────────────────────────────────

  defp use_cases(m, index) do
    each(m["useCases"], index.at ++ ["useCases"], fn c, path ->
      Enum.flat_map(["actors", "supporting", "realizedBy"], fn key ->
        each(c[key], path ++ [key], &entity(index, &1, &2))
      end) ++
        each(c["behaviors"], path ++ ["behaviors"], &known(index.behaviors, &1, &2, "behavior")) ++
        each(c["includes"], path ++ ["includes"], &known(index.use_cases, &1, &2, "use case"))
    end)
  end

  defp known(map, id, path, what) do
    if Map.has_key?(map, id),
      do: [],
      else: [Issue.error(Issue.path(path), ~s(Unknown #{what} "#{id}"))]
  end

  # ── R11: views ──────────────────────────────────────────────────────────

  defp views(doc, index) do
    each(doc["views"], ["views"], fn v, path ->
      entity(index, v["scope"], path ++ ["scope"]) ++ view(v, index, path)
    end)
  end

  defp view(%{"type" => type} = v, index, path)
       when type in ~w(architecture map dependency class) do
    shown = MapSet.new(v["entities"])
    {key, groups} = groups(v)

    each(v["entities"], path ++ ["entities"], &entity(index, &1, &2)) ++
      each(v["relationships"] || [], path ++ ["relationships"], &relationship(index, &1, &2)) ++
      members(groups, shown, path ++ [key]) ++
      figure(v, shown, index, path) ++
      class_members(v, shown, index, path) ++ collapsed(v, shown, groups, index, path)
  end

  defp view(%{"type" => "timeline"} = v, index, path),
    do: behavior_of_kind(index, v["timeline"], "timeline", path ++ ["timeline"])

  # What each model deploys on the view's nodes.
  defp view(%{"type" => "deployment"} = v, index, path) do
    projected = index.models |> Enum.map(&deployed(v, &1)) |> Enum.reduce(&MapSet.union/2)

    each(v["nodes"], path ++ ["nodes"], fn n, at ->
      entity(index, n, at) ++
        if Map.has_key?(index.entities, n) and not node?(index, n),
          do: [
            Issue.error(
              Issue.path(at),
              ~s("#{n}" is not a deployment node),
              "List deployment nodes here; what runs on them is shown inside them."
            )
          ],
          else: []
    end) ++
      each(v["relationships"] || [], path ++ ["relationships"], &relationship(index, &1, &2)) ++
      each(v["entities"] || [], path ++ ["entities"], fn e, at ->
        entity(index, e, at) ++
          if Map.has_key?(index.entities, e) and not MapSet.member?(projected, e),
            do: [
              Issue.error(
                Issue.path(at),
                ~s("#{e}" is not deployed on a node of this view),
                ~s(Add a "deployed-on" relationship from it to one of the view's nodes, or remove it.)
              )
            ],
            else: []
      end) ++
      each(v["collapsed"], path ++ ["collapsed"], fn c, at ->
        if MapSet.member?(projected, c) and node?(index, c),
          do: [],
          else: [
            Issue.error(
              Issue.path(at),
              ~s("#{c}" is not a node of this view),
              "Close only deployment nodes the view shows."
            )
          ]
      end)
  end

  defp view(%{"type" => "sequence"} = v, index, path),
    do: behavior_of_kind(index, v["interaction"], "interaction", path ++ ["interaction"])

  defp view(%{"type" => "activity"} = v, index, path),
    do: behavior_of_kind(index, v["activity"], "activity", path ++ ["activity"])

  defp view(%{"type" => "state"} = v, index, path),
    do: behavior_of_kind(index, v["stateMachine"], "state-machine", path ++ ["stateMachine"])

  defp view(%{"type" => "erd"} = v, index, path),
    do: each(v["dataTypes"], path ++ ["dataTypes"], &data_type(index, &1, &2))

  defp view(%{"type" => "dataflow"} = v, index, path),
    do: each(v["flows"], path ++ ["flows"], &known(index.data_flows, &1, &2, "data flow"))

  defp view(%{"type" => "extension"} = v, index, path),
    do: each(v["entities"], path ++ ["entities"], &entity(index, &1, &2))

  defp view(%{"type" => "usecase"} = v, index, path),
    do: each(v["useCases"], path ++ ["useCases"], &known(index.use_cases, &1, &2, "use case"))

  defp groups(%{"type" => "architecture", "groups" => groups}), do: {"groups", groups}
  defp groups(%{"type" => "dependency", "layers" => layers}), do: {"layers", layers}
  defp groups(_map), do: {"groups", []}

  # R18: a map's lanes, frames and details name entities of the map; an
  # entity is in one lane at most; a frame's entities share a lane; steps
  # are relationships.
  defp figure(%{"type" => "map"} = v, shown, index, path) do
    {lane_issues, lane_of} =
      for {lane, j} <- Enum.with_index(v["lanes"]),
          {member, k} <- Enum.with_index(lane["members"]),
          reduce: {[], %{}} do
        acc -> lane_member(acc, member, lane["id"], shown, path ++ ["lanes", j, "members", k])
      end

    duplicate_ids =
      repeated(
        ids_at(v["lanes"], path ++ ["lanes"]) ++ ids_at(v["groups"], path ++ ["groups"]),
        &~s(Duplicate lane or group id "#{&1}")
      )

    frames =
      each(v["groups"], path ++ ["groups"], fn g, at ->
        listed(g["members"], shown, at) ++ one_lane(g, v["lanes"], lane_of, at)
      end)

    details =
      for id <- v["details"] |> Map.keys() |> Enum.sort(), not MapSet.member?(shown, id) do
        Issue.error(Issue.path(path ++ ["details", id]), ~s("#{id}" is not in this view))
      end

    Enum.reverse(lane_issues) ++
      duplicate_ids ++
      frames ++
      each(v["steps"], path ++ ["steps"], &relationship(index, &1, &2)) ++ details
  end

  defp figure(_view, _shown, _index, _path), do: []

  # An entity of a lane: one of the view's, and in no other lane.
  defp lane_member({issues, lane_of}, member, lane, shown, path) do
    cond do
      not MapSet.member?(shown, member) ->
        {[Issue.error(Issue.path(path), ~s("#{member}" is not in this view)) | issues], lane_of}

      Map.has_key?(lane_of, member) ->
        issue =
          Issue.error(
            Issue.path(path),
            ~s("#{member}" is already in lane "#{lane_of[member]}"),
            "Put each entity in one lane."
          )

        {[issue | issues], lane_of}

      true ->
        {issues, Map.put(lane_of, member, lane)}
    end
  end

  # Entities of a frame that the view shows.
  defp listed(list, shown, path) do
    for {member, k} <- Enum.with_index(list), not MapSet.member?(shown, member) do
      Issue.error(Issue.path(path ++ ["members", k]), ~s("#{member}" is not in this view))
    end
  end

  defp one_lane(_group, [], _lane_of, _path), do: []

  defp one_lane(g, _lanes, lane_of, path) do
    if g["members"] |> Enum.map(&Map.get(lane_of, &1, "")) |> Enum.uniq() |> length() > 1,
      do: [
        Issue.error(
          Issue.path(path ++ ["members"]),
          ~s(The entities of group "#{g["id"]}" are in more than one lane),
          "Put the entities of one group in one lane, or make two groups."
        )
      ],
      else: []
  end

  # R11: a class view's members name classes of the view, and the
  # attributes, operations and literals they have.
  defp class_members(%{"type" => "class"} = v, shown, index, path) do
    Enum.flat_map(Enum.sort(v["members"]), fn {id, names} ->
      at = path ++ ["members", id]

      case {MapSet.member?(shown, id), index.entities[id]} do
        {false, _} -> [Issue.error(Issue.path(at), ~s("#{id}" is not in this view))]
        {true, nil} -> []
        {true, e} -> named_members(e, versions(index, id), names, at)
      end
    end)
  end

  defp class_members(_view, _shown, _index, _path), do: []

  # The members of any version of the entity, in the model or before a change.
  defp named_members(e, versions, names, path) do
    all =
      Enum.flat_map(versions, fn v ->
        Enum.map((v["attributes"] || []) ++ (v["operations"] || []), & &1["name"]) ++
          (v["literals"] || [])
      end)

    hint = fn
      _name when all == [] -> ~s(Add it to the entity's "attributes", "operations" or "literals".)
      name -> did_you_mean(name, all, "member")
    end

    for {n, j} <- Enum.with_index(names), n not in all do
      Issue.error(
        Issue.path(path ++ [j]),
        ~s("#{e["name"]}" has no attribute, operation or literal "#{n}"),
        hint.(n)
      )
    end
  end

  # What a deployment view shows (§6) in one model: its nodes, the nodes
  # inside them that hold something shown, and what is deployed on them. An
  # entity deployed on several shown nodes is on the first one.
  defp deployed(v, index) do
    children = Enum.group_by(index.model["entities"], & &1["parent"], & &1["id"])
    nodes = Enum.reduce(v["nodes"], [], &add_node(&1, &2, children, index))
    shown_nodes = MapSet.new(nodes)

    node_of =
      Enum.reduce(index.model["relationships"], %{}, fn r, node_of ->
        if r["kind"] == "deployed-on" and MapSet.member?(shown_nodes, r["target"]) and
             not node?(index, r["source"]) and not Map.has_key?(node_of, r["source"]),
           do: Map.put(node_of, r["source"], r["target"]),
           else: node_of
      end)

    wanted = v["entities"] && MapSet.new(v["entities"])

    deployed =
      for {id, _node} <- node_of,
          Map.has_key?(index.entities, id),
          is_nil(wanted) or MapSet.member?(wanted, id),
          do: id

    holders = Enum.map(deployed, &node_of[&1])
    inner = Map.new(children, fn {parent, ids} -> {parent, Enum.filter(ids, &(&1 in nodes))} end)
    kept = Enum.filter(nodes, &(&1 in v["nodes"] or holds?(&1, holders, inner, [])))

    MapSet.new(kept ++ deployed)
  end

  defp add_node(id, nodes, children, index) do
    if id in nodes or not node?(index, id),
      do: nodes,
      else:
        Enum.reduce(Map.get(children, id, []), nodes ++ [id], &add_node(&1, &2, children, index))
  end

  # A node holds something shown, itself or in a node inside it. `seen`
  # stops a containment cycle, which R2 reports.
  defp holds?(id, holders, inner, seen) do
    id in holders or
      (id not in seen and
         Enum.any?(Map.get(inner, id, []), &holds?(&1, holders, inner, [id | seen])))
  end

  # Groups and layers list only entities that the view shows.
  defp members(groups, shown, path) do
    for {g, j} <- Enum.with_index(groups),
        {member, k} <- Enum.with_index(g["members"]),
        not MapSet.member?(shown, member) do
      Issue.error(Issue.path(path ++ [j, "members", k]), ~s("#{member}" is not in this view))
    end
  end

  # An entity is inside a group in one model at least.
  defp in_group?(index, id, group), do: Enum.any?(versions(index, id), &(&1["parent"] == group))

  defp collapsed(%{"type" => "map"} = v, shown, _groups, index, path) do
    each(v["passThrough"], path ++ ["passThrough"], &entity(index, &1, &2)) ++
      each(v["collapsed"], path ++ ["collapsed"], fn c, at ->
        cond do
          not MapSet.member?(shown, c) ->
            [Issue.error(Issue.path(at), ~s("#{c}" is not in this view))]

          not Enum.any?(v["entities"], &in_group?(index, &1, c)) ->
            [
              Issue.error(
                Issue.path(at),
                ~s("#{c}" has nothing inside it in this view),
                ~s|A group is an entity whose children (entities with "parent" set to it) are also in the map.|
              )
            ]

          true ->
            []
        end
      end)
  end

  defp collapsed(%{"type" => "architecture"} = v, shown, groups, _index, path) do
    each(v["collapsed"], path ++ ["collapsed"], fn c, at ->
      if MapSet.member?(shown, c) or Enum.any?(groups, &(&1["id"] == c)),
        do: [],
        else: [Issue.error(Issue.path(at), ~s("#{c}" is not in this view))]
    end)
  end

  defp collapsed(_view, _shown, _groups, _index, _path), do: []

  defp behavior_of_kind(index, id, kind, path) do
    case index.behaviors[id] do
      nil ->
        [Issue.error(Issue.path(path), ~s(Unknown behavior "#{id}"))]

      %{"kind" => ^kind} ->
        []

      %{"kind" => other} ->
        [Issue.error(Issue.path(path), ~s("#{id}" is a #{other}, expected #{kind}))]
    end
  end

  # ── R13, R14: walkthroughs ──────────────────────────────────────────────

  defp walkthroughs(doc, index) do
    [model | _] = index.models

    each(doc["walkthroughs"], ["walkthroughs"], fn w, path ->
      was = Enum.find(index.models, &(&1.at == path ++ ["before"]))
      walkthrough(w, doc, model, was, path)
    end)
  end

  # `index` is the document's model, and `was` the walkthrough's "before",
  # when it has one.
  defp walkthrough(w, doc, index, was, path) do
    known = fn key, at -> known_ref(key, at, index, was) end

    story(w, path) ++
      needs_before(w, path) ++
      tour(w, path) ++
      new_system(w, path) ++
      same_ends(w["before"], doc["model"], path ++ ["before"]) ++
      options(w, index, path) ++
      builds_design(w, doc["walkthroughs"], path) ++
      view_ref(w["overview"], index, path ++ ["overview"]) ++
      each(w["marks"], path ++ ["marks"], fn m, at ->
        known.(m["ref"], at ++ ["ref"]) ++ mark_state(m, index, was, at)
      end) ++
      each(w["scenes"], path ++ ["scenes"], fn s, at -> scene(s, w, index, known, at) end)
  end

  # R14: a change, and a design with a base, say how it is before and after.
  defp story(%{"kind" => kind, "story" => story} = w, path)
       when kind == "change" or kind == "design" do
    if new_system?(w) do
      []
    else
      for side <- ["before", "after"], is_nil(story[side]) or story[side] == "" do
        Issue.error(
          Issue.path(path ++ ["story", side]),
          ~s(A #{kind} walkthrough needs "story.#{side}"),
          story_hint(kind, side)
        )
      end
    end
  end

  defp story(_walkthrough, _path), do: []

  defp story_hint("change", side),
    do:
      ~s(Say in one line how it is #{side} the change, or set "kind": "tour" for a tour of code as it is.)

  defp story_hint("design", side), do: "Say in one line how the system is #{side} the design."

  # A design with no base describes a new system.
  defp new_system?(w), do: w["kind"] == "design" and (w["source"] || %{})["base"] in [nil, ""]

  # R14: a change, and a design with a base, hold the model before it.
  defp needs_before(%{"kind" => kind} = w, path) when kind in ["change", "design"] do
    if new_system?(w) or is_map(w["before"]),
      do: [],
      else: [
        Issue.error(
          Issue.path(path ++ ["before"]),
          ~s(A #{kind} walkthrough needs "before"),
          ~s(Write the model of the system before the change in "before": the elements the walkthrough shows, as they were. An element that stays keeps its id.)
        )
      ]
  end

  defp needs_before(_walkthrough, _path), do: []

  @new_system_hint ~s(A design with no "source.base" is a new system, where everything is new. To change a system that exists, give the commit it starts from in "source.base".)

  # R14: in a new system everything is new, so there are no marks and no "before".
  defp new_system(w, path) do
    if new_system?(w) do
      marks =
        each(w["marks"], path ++ ["marks"], fn _, at ->
          [Issue.error(Issue.path(at), "A design of a new system has no marks", @new_system_hint)]
        end)

      marks ++
        no_before(w, path, ~s(A design of a new system has no "before"), @new_system_hint)
    else
      []
    end
  end

  defp no_before(%{"before" => before}, path, message, hint) when is_map(before),
    do: [Issue.error(Issue.path(path ++ ["before"]), message, hint)]

  defp no_before(_walkthrough, _path, _message, _hint), do: []

  @same_ends_hint ~s(A line that now joins other elements is a new line: give it an id of its own, and keep the old one only in "before".)

  # R20: a line in both models joins the same two elements. A line that now
  # joins other elements is a new line, with an id of its own.
  defp same_ends(nil, _model, _path), do: []

  defp same_ends(before, model, path) do
    source_target = &{&1["source"], &1["target"]}
    from_to = &{&1["from"], &1["to"]}

    lines_ends(
      before["relationships"],
      model["relationships"],
      source_target,
      path,
      "relationships"
    ) ++
      lines_ends(before["dataRelations"], model["dataRelations"], from_to, path, "dataRelations") ++
      lines_ends(before["dataFlows"], model["dataFlows"], source_target, path, "dataFlows") ++
      each(before["behaviors"], path ++ ["behaviors"], fn b, at ->
        same = Enum.find(model["behaviors"], &(&1["id"] == b["id"] and &1["kind"] == b["kind"]))
        behavior_ends(b, same, at)
      end)
  end

  defp lines_ends(was, now, ends, path, key) do
    later = Map.new(now, &{&1["id"], &1})

    each(was, path ++ [key], fn t, at ->
      with %{} = n <- later[t["id"]],
           {{a, b}, {c, d}} when {a, b} != {c, d} <- {ends.(t), ends.(n)} do
        [
          Issue.error(
            Issue.path(at),
            ~s("#{t["id"]}" joins "#{a}" to "#{b}" before the change, and "#{c}" to "#{d}" after it),
            @same_ends_hint
          )
        ]
      else
        _ -> []
      end
    end)
  end

  defp behavior_ends(%{"kind" => "activity"} = b, %{} = after_, path),
    do: lines_ends(b["flows"], after_["flows"], &{&1["from"], &1["to"]}, path, "flows")

  defp behavior_ends(%{"kind" => "state-machine"} = b, %{} = after_, path),
    do:
      lines_ends(
        b["transitions"],
        after_["transitions"],
        &{&1["from"], &1["to"]},
        path,
        "transitions"
      )

  defp behavior_ends(%{"kind" => "interaction"} = b, %{} = after_, path) do
    now = Map.new(messages(after_["steps"]), &{&1["id"], &1})

    for m <- messages(b["steps"]),
        n = now[m["id"]],
        not is_nil(n),
        n["from"] != m["from"] or n["to"] != m["to"] do
      Issue.error(
        Issue.path(path ++ ["steps"]),
        ~s(The message "#{m["id"]}" goes from "#{m["from"]}" to "#{m["to"]}" before the change, and from "#{n["from"]}" to "#{n["to"]}" after it),
        @same_ends_hint
      )
    end
  end

  defp behavior_ends(_before, _after, _path), do: []

  # R14: only a design has options, and an option's view is in the document.
  defp options(w, index, path) do
    each(w["options"], path ++ ["options"], fn o, at ->
      kind =
        if w["kind"] == "design",
          do: [],
          else: [
            Issue.error(
              Issue.path(at),
              "A #{w["kind"]} has no options",
              ~s(Options are what a design considered and did not choose. Set "kind": "design", or remove them.)
            )
          ]

      kind ++ view_ref(o["view"], index, at ++ ["view"])
    end)
  end

  # R14: only a change names the design it builds; in this document, it is a design.
  defp builds_design(%{"source" => %{"design" => design}} = w, all, path)
       when is_binary(design) do
    at = Issue.path(path ++ ["source", "design"])

    cond do
      w["kind"] != "change" ->
        [
          Issue.error(
            at,
            "A #{w["kind"]} does not build a design",
            "Only a change names the design it builds."
          )
        ]

      String.contains?(design, "#") ->
        []

      true ->
        case Enum.find(all, &(&1["id"] == design)) do
          nil ->
            [
              Issue.error(
                at,
                ~s(Unknown walkthrough "#{design}"),
                ~s(Name a design in this document by its id, or one in another document as "<file>#<id>".)
              )
            ]

          %{"kind" => "design"} ->
            []

          %{"kind" => other} ->
            [Issue.error(at, ~s("#{design}" is a #{other}, not a design))]
        end
    end
  end

  defp builds_design(_walkthrough, _all, _path), do: []

  # R14: a tour has no marks and no "before".
  defp tour(%{"kind" => "tour", "marks" => marks} = w, path) do
    each(marks, path ++ ["marks"], fn _, at ->
      [
        Issue.error(
          Issue.path(at),
          "A tour has no marks",
          ~s(A tour shows code as it is. Remove the marks, or set "kind": "change".)
        )
      ]
    end) ++
      no_before(
        w,
        path,
        ~s(A tour has no "before"),
        ~s(A tour shows code as it is. Remove "before", or set "kind": "change".)
      )
  end

  defp tour(_walkthrough, _path), do: []

  defp view_ref(nil, _index, _path), do: []

  defp view_ref(id, index, path) do
    if Map.has_key?(index.views, id),
      do: [],
      else: [Issue.error(Issue.path(path), ~s(Unknown view "#{id}"))]
  end

  @marks_hint ~s(Poney finds what is new, changed and removed from "before" and the model. Give a mark only for a note, or to mark as changed an element whose description stayed the same.)

  # R13: a mark agrees with the two models. "new" is not in "before",
  # "removed" is not in the model, and "changed" is in both.
  defp mark_state(_mark, _index, nil, _path), do: []

  defp mark_state(m, index, was, path) do
    with {:ok, ref} <- Ref.parse(m["ref"]),
         {before?, after?} when before? or after? <- {exists?(ref, was), exists?(ref, index)},
         message when is_binary(message) <- mark_message(m["ref"], m["state"], before?, after?) do
      [Issue.error(Issue.path(path ++ ["state"]), message, @marks_hint)]
    else
      _ -> []
    end
  end

  defp mark_message(ref, "new", true, _after?), do: ~s("#{ref}" is marked new but is in "before")

  defp mark_message(ref, "removed", _before?, true),
    do: ~s("#{ref}" is marked removed but is in the model)

  defp mark_message(ref, "changed", true, false),
    do: ~s("#{ref}" is marked changed but is not in the model)

  defp mark_message(ref, "changed", false, true),
    do: ~s("#{ref}" is marked changed but is not in "before")

  defp mark_message(_ref, _state, _before?, _after?), do: nil

  defp scene(s, w, index, known, path) do
    tour_code(s, w, path) ++
      view_ref(s["view"], index, path ++ ["view"]) ++
      each(s["focus"], path ++ ["focus"], known) ++
      each(s["callouts"], path ++ ["callouts"], &known.(&1["target"], &2 ++ ["target"])) ++
      each(s["trace"], path ++ ["trace"], &known.(&1["ref"], &2 ++ ["ref"])) ++
      each(s["effects"], path ++ ["effects"], &known.(&1["target"], &2 ++ ["target"])) ++
      each(s["badges"], path ++ ["badges"], &known.(&1["target"], &2 ++ ["target"]))
  end

  # A tour shows code as it is, and a design has no diff yet: only unchanged lines.
  defp tour_code(s, %{"kind" => kind}, path) when kind in ["tour", "design"] do
    for {c, k} <- Enum.with_index(s["code"]),
        {h, i} <- Enum.with_index(c["hunks"]),
        {l, j} <- Enum.with_index(h["lines"]),
        l["kind"] != "ctx" do
      Issue.error(
        Issue.path(path ++ ["code", k, "hunks", i, "lines", j, "kind"]),
        code_message(kind, l["kind"]),
        ~s(Show an excerpt with "start" and "text", or use "ctx" lines.)
      )
    end
  end

  defp tour_code(_scene, _walkthrough, _path), do: []

  defp code_message("tour", line), do: ~s(A tour shows code as it is, but this line is "#{line}")
  defp code_message("design", line), do: ~s(A design has no diff yet, but this line is "#{line}")

  defp known_ref(key, path, index, was) do
    case Ref.parse(key) do
      :error ->
        [
          Issue.error(
            Issue.path(path),
            ~s("#{key}" is not a ref),
            ~s(Write refs as "entity:<id>", "relationship:<id>", "state:<machine>:<id>", "transition:<machine>:<id>", "message:<interaction>:<id>" or "dataType:<id>#<field>".)
          )
        ]

      {:ok, ref} ->
        if exists?(ref, index) or (was != nil and exists?(ref, was)),
          do: [],
          else: [
            Issue.error(
              Issue.path(path),
              ~s(Nothing in the model matches "#{key}"),
              did_you_mean(key, Enum.uniq(ref_keys(index) ++ ref_keys(was)), "element")
            )
          ]
    end
  end

  # Every ref key of a model, for suggestions.
  defp ref_keys(nil), do: []

  defp ref_keys(index) do
    Enum.map(Map.keys(index.entities), &"entity:#{&1}") ++
      Enum.map(Map.keys(index.relationships), &"relationship:#{&1}") ++
      Enum.flat_map(index.data_types, fn {id, d} ->
        ["dataType:#{id}" | Enum.map(d["fields"], &"dataType:#{id}##{&1["name"]}")]
      end) ++
      Enum.map(Map.keys(index.use_cases), &"useCase:#{&1}") ++
      Enum.flat_map(index.behaviors, fn {id, b} -> ["behavior:#{id}" | behavior_keys(id, b)] end)
  end

  defp behavior_keys(id, %{"kind" => "interaction"} = b),
    do: Enum.map(messages(b["steps"]), &"message:#{id}:#{&1["id"]}")

  defp behavior_keys(id, %{"kind" => "activity"} = b),
    do: Enum.map(b["nodes"], &"activityNode:#{id}:#{&1["id"]}")

  defp behavior_keys(id, %{"kind" => "state-machine"} = b),
    do:
      Enum.map(b["states"], &"state:#{id}:#{&1["id"]}") ++
        Enum.map(b["transitions"], &"transition:#{id}:#{&1["id"]}")

  defp behavior_keys(_id, %{"kind" => "timeline"}), do: []

  # ── R12, W1 ─────────────────────────────────────────────────────────────

  defp default_view(doc, index) do
    case doc["project"]["defaultView"] do
      nil ->
        []

      id ->
        if Map.has_key?(index.views, id),
          do: [],
          else: [Issue.error("project.defaultView", ~s(Unknown view "#{id}"))]
    end
  end

  # The kinds of the entities of every model: an entity in several is the
  # first one's.
  defp styles(doc, index) do
    styled = doc["presentation"]["kinds"]

    # A kind with a default style takes it.
    index.models
    |> Enum.flat_map(& &1.model["entities"])
    |> Enum.map(& &1["id"])
    |> Enum.uniq()
    |> Enum.map(&index.entities[&1]["kind"])
    |> Enum.uniq()
    |> Enum.reject(&(Map.has_key?(styled, &1) or &1 in @styled_by_default))
    |> Enum.map(
      &Issue.warning(
        "presentation.kinds.#{&1}",
        ~s(No style for entity kind "#{&1}"; readers use a default)
      )
    )
  end

  # ── §8.4: extensions ────────────────────────────────────────────────────

  defp extensions(doc, index) do
    declared = MapSet.new(doc["extensions"], & &1["name"])

    uses =
      each(doc["extensions"], ["extensions"], fn use, at ->
        if use["required"],
          do: [
            Issue.error(
              Issue.path(at),
              ~s(This document requires the "#{use["name"]}" extension, which this reader does not know)
            )
          ],
          else: [
            Issue.warning(
              Issue.path(at),
              ~s(Extension "#{use["name"]}" is not known here; its data is kept but not checked)
            )
          ]
      end)

    uses ++
      Enum.flat_map(index.models, &model_extensions(&1.model, &1.at, declared)) ++
      each(doc["views"], ["views"], fn v, at ->
        facets(v["ext"], declared, at) ++ extension_view(v, declared, at)
      end)
  end

  # The kinds and facets of one model: the document's, or one before a change.
  defp model_extensions(m, path, declared) do
    each(m["entities"], path ++ ["entities"], fn e, at ->
      kind(e["kind"], @core_entity_kinds, declared, at ++ ["kind"]) ++
        facets(e["ext"], declared, at)
    end) ++
      each(m["relationships"], path ++ ["relationships"], fn r, at ->
        kind(r["kind"], @core_relationship_kinds, declared, at ++ ["kind"]) ++
          facets(r["ext"], declared, at)
      end) ++
      each(m["dataTypes"], path ++ ["dataTypes"], &facets(&1["ext"], declared, &2)) ++
      each(m["useCases"], path ++ ["useCases"], &facets(&1["ext"], declared, &2))
  end

  defp kind(kind, core, declared, path) do
    cond do
      kind in core ->
        []

      not String.contains?(kind, "/") ->
        [Issue.error(Issue.path(path), ~s(Unknown kind "#{kind}"))]

      true ->
        [namespace | _] = String.split(kind, "/", parts: 2)

        if MapSet.member?(declared, namespace),
          do: [],
          else: [
            Issue.error(
              Issue.path(path),
              ~s(Kind "#{kind}" uses the undeclared extension "#{namespace}")
            )
          ]
    end
  end

  defp facets(ext, declared, path) do
    for namespace <- ext |> Map.keys() |> Enum.sort(), not MapSet.member?(declared, namespace) do
      Issue.error(
        Issue.path(path ++ ["ext", namespace]),
        ~s(Data for the undeclared extension "#{namespace}")
      )
    end
  end

  defp extension_view(%{"type" => "extension", "extension" => name}, declared, path) do
    [namespace | _] = String.split(name, "/", parts: 2)

    if MapSet.member?(declared, namespace),
      do: [],
      else: [
        Issue.error(
          Issue.path(path ++ ["extension"]),
          ~s(View uses the undeclared extension "#{namespace}")
        )
      ]
  end

  defp extension_view(_view, _declared, _path), do: []

  # ── "Did you mean" ──────────────────────────────────────────────────────

  @doc false
  @spec suggest(String.t(), Enumerable.t()) :: [String.t()]
  def suggest(value, candidates) do
    scored =
      for c <- candidates,
          d = distance(value, c),
          d <= max(2, div(max(String.length(value), String.length(c)), 3)) or
            String.contains?(c, value) or
            String.contains?(value, c) do
        {d, c}
      end

    case Enum.sort(scored) do
      [] ->
        []

      [{best, _} | _] = sorted ->
        sorted
        |> Enum.filter(fn {d, _} -> d <= best + 1 end)
        |> Enum.take(3)
        |> Enum.map(&elem(&1, 1))
    end
  end

  defp did_you_mean(value, candidates, what) do
    case suggest(value, candidates) do
      [] -> "Add a #{what} with this id, or use an existing one."
      found -> "Did you mean #{Enum.map_join(found, " or ", &~s("#{&1}"))}?"
    end
  end

  # Levenshtein distance, one row at a time.
  defp distance(a, b) do
    b = String.graphemes(b)
    first = Enum.to_list(0..length(b))

    a
    |> String.graphemes()
    |> Enum.with_index(1)
    |> Enum.reduce(first, fn {ca, i}, above -> row(ca, i, b, above) end)
    |> List.last()
  end

  # The next row: each cell from the cell to its left, above, and above-left.
  defp row(ca, i, b, above) do
    above = List.to_tuple(above)

    b
    |> Enum.with_index(1)
    |> Enum.reduce([i], fn {cb, j}, [left | _] = acc ->
      cost = if ca == cb, do: 0, else: 1
      [min(min(elem(above, j) + 1, left + 1), elem(above, j - 1) + cost) | acc]
    end)
    |> Enum.reverse()
  end
end
