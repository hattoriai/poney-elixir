defmodule Poney.Upgrade do
  @moduledoc false

  # Brings a document written for an earlier version of the format to the
  # current one (§11): a reader must open 0.1.0, 0.2.0, 0.3.0 and 0.4.0
  # documents as they are.
  #
  # 0.4.0 → 0.5.0, the model before a change: each change, and each design
  # with "source.base", gets "before": the model without what its marks call
  # new, with what "removed" held, and without the elements that lose what
  # they need (a line without one of its ends, a step without its
  # participant). "removed" goes. Each view a walkthrough shows that drew the
  # removed entities (a map, a class or deployment view, an extension view)
  # lists them, as a reader drew them before. Each mark gets the state that
  # the two models give.
  #
  # 0.3.0 → 0.4.0 only adds to the format (design walkthroughs): the version
  # changes, and nothing else.
  #
  # 0.2.0 → 0.3.0 only adds to the format (class diagrams, native apps,
  # repositories, figures, timelines, deployment): the version changes, and
  # nothing else.
  #
  # 0.1.0 → 0.2.0, the names that follow the industry's terms:
  #   * entity kinds "module" → "component" (C4), "queue" → "message-broker",
  #     with their styles; the old default labels are renamed too;
  #   * data relation ends (crow's foot) "one" → "exactly-one",
  #     "many" → "zero-or-many";
  #   * use cases (UML): model.capabilities → model.useCases, the use case
  #     view's "capabilities" → "useCases", refs "capability:…" → "useCase:…";
  #   * activities (UML): behavior kind "process" → "activity", the activity
  #     view's "process" → "activity", nodes "start"/"end" → "initial"/"final";
  #   * states: kind "normal" → "state";
  #   * the tone "poney" → "accent", the view category "capabilities" →
  #     "use-cases".

  @entity_kinds %{"module" => "component", "queue" => "message-broker"}
  @old_labels %{"module" => {"Module", "Component"}, "queue" => {"Event bus", "Message broker"}}
  @cardinalities %{"one" => "exactly-one", "many" => "zero-or-many"}

  @doc "The document in the current version: unchanged when it is current, or not of an earlier version."
  @spec upgrade(term()) :: term()
  def upgrade(%{"poneyVersion" => "0.1.0"} = doc), do: doc |> to_020() |> upgrade()

  def upgrade(%{"poneyVersion" => "0.2.0"} = doc),
    do: doc |> Map.put("poneyVersion", "0.3.0") |> upgrade()

  def upgrade(%{"poneyVersion" => "0.3.0"} = doc),
    do: doc |> Map.put("poneyVersion", "0.4.0") |> upgrade()

  def upgrade(%{"poneyVersion" => "0.4.0"} = doc), do: to_050(doc)
  def upgrade(doc), do: doc

  # ── 0.4.0 → 0.5.0 ──────────────────────────────────────────────────────
  # On JSON that is not checked yet: a value of the wrong shape is left for
  # the shape check to report.

  # The views that drew the removed elements of a 0.4.0 change.
  @drew_removed ~w(map class deployment extension)

  defp to_050(doc) do
    doc = Map.put(doc, "poneyVersion", "0.5.0")
    model = if is_map(doc["model"]), do: doc["model"], else: %{}

    case doc do
      %{"walkthroughs" => walkthroughs} when is_list(walkthroughs) ->
        {walkthroughs, views} =
          Enum.map_reduce(walkthroughs, doc["views"], &walkthrough_050(&1, &2, model))

        doc |> Map.put("walkthroughs", walkthroughs) |> put_views(views)

      _ ->
        doc
    end
  end

  defp put_views(doc, nil), do: doc
  defp put_views(doc, views), do: Map.put(doc, "views", views)

  # A walkthrough, and the document's views with the removed entities listed.
  defp walkthrough_050(w, views, model) when is_map(w) do
    removed = if is_map(w["removed"]), do: w["removed"], else: %{}
    w = Map.delete(w, "removed")

    if has_before?(w), do: change_050(w, views, model, removed), else: {w, views}
  end

  defp walkthrough_050(w, views, _model), do: {w, views}

  # A change, and a design with a base; not a tour or a design of a new system.
  defp has_before?(w) do
    source = if is_map(w["source"]), do: w["source"], else: %{}

    case w["kind"] do
      "tour" -> false
      "design" -> source["base"] not in [nil, false, ""]
      _change -> true
    end
  end

  defp change_050(w, views, model, removed) do
    added =
      for %{"state" => "new", "ref" => ref} when is_binary(ref) <- objects(w["marks"]),
          into: MapSet.new(),
          do: ref

    before = before_model(model, added, removed)
    {was, now} = {ref_keys(before), ref_keys(model)}

    w =
      w
      |> Map.put("before", before)
      |> update_list("marks", &mark_050(&1, was, now))

    gone = for e <- objects(removed["entities"]), do: e["id"]
    gone_lines = for r <- objects(removed["relationships"]), do: r["id"]

    if gone == [] and gone_lines == [],
      do: {w, views},
      else: show_removed(w, views, gone, gone_lines)
  end

  defp mark_050(m, was, now) do
    ref = if is_binary(m["ref"]), do: m["ref"], else: ""

    case {MapSet.member?(was, ref), MapSet.member?(now, ref), m["state"]} do
      {false, true, _state} -> Map.put(m, "state", "new")
      {true, false, _state} -> Map.put(m, "state", "removed")
      {true, true, state} when state != "changed" -> Map.put(m, "state", "changed")
      _ -> m
    end
  end

  # The views the walkthrough shows, written in it or named, list the
  # removed entities and relationships, so the picture before the change
  # still has them.
  defp show_removed(w, views, gone, gone_lines) do
    list = &list_removed(&1, gone, gone_lines)

    w =
      w
      |> update_map("overview", list)
      |> update_list("scenes", fn s -> update_map(s, "view", list) end)

    named =
      [w["overview"] | for(s <- objects(w["scenes"]), do: s["view"])]
      |> Enum.filter(&is_binary/1)

    {w, Enum.reduce(named, views, &update_view_named(&2, &1, list))}
  end

  # The view of that id; the last one, when two share it.
  defp update_view_named(views, id, fun) when is_list(views) do
    case views
         |> Enum.with_index()
         |> Enum.filter(fn {v, _} -> is_map(v) and v["id"] == id end) do
      [] -> views
      found -> List.update_at(views, found |> List.last() |> elem(1), fun)
    end
  end

  defp update_view_named(views, _id, _fun), do: views

  # An extension view that lists no entities draws them all.
  defp list_removed(%{"type" => type} = v, gone, gone_lines) when type in @drew_removed do
    v =
      case v["entities"] do
        [_ | _] = ids -> Map.put(v, "entities", add_new(ids, gone))
        _ -> v
      end

    case v["relationships"] do
      ids when is_list(ids) -> Map.put(v, "relationships", add_new(ids, gone_lines))
      _ -> v
    end
  end

  defp list_removed(v, _gone, _gone_lines), do: v

  defp add_new(ids, more), do: Enum.reduce(more, ids, &if(&1 in &2, do: &2, else: &2 ++ [&1]))

  # The model before a 0.4.0 change: the model without what is new, with
  # what was removed, and with every reference that still resolves.
  defp before_model(model, added, removed) do
    keep = fn prefix -> &(not MapSet.member?(added, key([prefix, &1["id"]]))) end
    transitions = objects(removed["transitions"])

    data_types =
      for t <- objects(model["dataTypes"]), keep.("dataType:").(t) do
        fields = objects(t["fields"])
        Map.put(t, "fields", Enum.reject(fields, &new_field?(added, t, &1)))
      end

    behaviors =
      for b <- objects(model["behaviors"]),
          keep.("behavior:").(b),
          do: behavior_before(b, added, transitions)

    model
    |> Map.merge(%{
      "entities" =>
        Enum.filter(objects(model["entities"]), keep.("entity:")) ++
          objects(removed["entities"]),
      "relationships" =>
        Enum.filter(objects(model["relationships"]), keep.("relationship:")) ++
          objects(removed["relationships"]),
      "dataTypes" => data_types,
      "dataRelations" => Enum.filter(objects(model["dataRelations"]), keep.("dataRelation:")),
      "dataFlows" => Enum.filter(objects(model["dataFlows"]), keep.("dataFlow:")),
      "useCases" => Enum.filter(objects(model["useCases"]), keep.("useCase:")),
      "behaviors" => behaviors
    })
    |> prune_all()
    |> Map.reject(fn {_key, value} -> value == [] end)
  end

  defp new_field?(added, t, f),
    do: MapSet.member?(added, key(["dataType:", t["id"], "#", f["name"]]))

  defp behavior_before(%{"kind" => "interaction"} = b, added, _transitions) do
    new? = &MapSet.member?(added, step_key(b, &1))
    Map.put(b, "steps", without_new_steps(objects(b["steps"]), new?))
  end

  defp behavior_before(%{"kind" => "activity"} = b, added, _transitions) do
    b
    |> Map.put("nodes", inner(b, "nodes", "activityNode", added))
    |> Map.put("flows", inner(b, "flows", "activityFlow", added))
  end

  defp behavior_before(%{"kind" => "state-machine"} = b, added, transitions) do
    removed =
      for %{"transition" => t} = r <- transitions,
          r["stateMachine"] == b["id"],
          is_map(t),
          do: t

    b
    |> Map.put("states", inner(b, "states", "state", added))
    |> Map.put("transitions", inner(b, "transitions", "transition", added) ++ removed)
  end

  defp behavior_before(b, _added, _transitions), do: b

  # The elements of a behavior that are not new.
  defp inner(b, key, kind, added),
    do:
      Enum.reject(
        objects(b[key]),
        &MapSet.member?(added, key([kind, ":", b["id"], ":", &1["id"]]))
      )

  defp step_key(b, s),
    do:
      key([
        if(s["type"] == "fragment", do: "fragment", else: "message"),
        ":",
        b["id"],
        ":",
        s["id"]
      ])

  # The steps without the new ones. The steps of a new fragment stay, in its place.
  defp without_new_steps(steps, new?) do
    Enum.flat_map(steps, fn
      %{"type" => "fragment"} = s ->
        branches =
          for br <- objects(s["branches"]),
              do: Map.put(br, "steps", without_new_steps(objects(br["steps"]), new?))

        if new?.(s),
          do: Enum.flat_map(branches, & &1["steps"]),
          else: [Map.put(s, "branches", branches)]

      s ->
        if new?.(s), do: [], else: [s]
    end)
  end

  # Removing an element can leave another without what it needs: again,
  # until nothing changes.
  defp prune_all(m) do
    case prune(m) do
      ^m -> m
      pruned -> prune_all(pruned)
    end
  end

  # Removes each reference to an element that is not in the model, and each
  # element that cannot be without it.
  defp prune(m) do
    entities = ids(m["entities"])
    tables = Map.new(objects(m["dataTypes"]), &{&1["id"], &1})
    table_ids = tables |> Map.keys() |> MapSet.new()
    relationships = ids(m["relationships"])
    fields_of = &(tables |> Map.get(&1, %{}) |> Map.get("fields") |> objects())
    both? = &(MapSet.member?(&1, &2) and MapSet.member?(&1, &3))

    lines =
      for r <- objects(m["relationships"]),
          both?.(entities, r["source"], r["target"]),
          do: only_listed(r, "data", table_ids)

    data_relations =
      for r <- objects(m["dataRelations"]),
          Map.has_key?(tables, r["from"]) and Map.has_key?(tables, r["to"]),
          do: data_relation_via(r, fields_of)

    data_flows =
      for f <- objects(m["dataFlows"]),
          both?.(entities, f["source"], f["target"]),
          f = f |> drop_missing("via", relationships) |> only_listed("data", table_ids),
          not is_list(f["data"]) or f["data"] != [],
          do: f

    behaviors =
      Enum.flat_map(
        objects(m["behaviors"]),
        &prune_behavior(&1, entities, relationships, table_ids)
      )

    m =
      m
      |> update_list("entities", &drop_missing(&1, "parent", entities))
      |> update_list("dataTypes", fn t ->
        t
        |> drop_missing("ownedBy", entities)
        |> drop_missing("storedIn", entities)
        |> update_list("fields", &foreign_key(&1, fields_of))
      end)
      |> Map.merge(%{
        "relationships" => lines,
        "dataRelations" => data_relations,
        "dataFlows" => data_flows,
        "behaviors" => behaviors
      })

    {behaviors, use_cases} = {ids(m["behaviors"]), ids(m["useCases"])}

    use_cases =
      for c <- objects(m["useCases"]),
          c =
            c
            |> only_listed("actors", entities)
            |> only_listed("supporting", entities)
            |> only_listed("realizedBy", entities)
            |> only_listed("behaviors", behaviors)
            |> only_listed("includes", use_cases),
          match?([_ | _], c["actors"]),
          do: c

    Map.put(m, "useCases", use_cases)
  end

  # A data relation's "via" is a field of one of its ends.
  defp data_relation_via(r, fields_of) do
    via? = &Enum.any?(fields_of.(&1), fn f -> f["name"] == r["via"] end)

    if Map.has_key?(r, "via") and not Enum.any?([r["from"], r["to"]], via?),
      do: Map.delete(r, "via"),
      else: r
  end

  # A field's foreign key names a field that is in the model.
  defp foreign_key(%{"references" => ref} = f, fields_of) when is_map(ref) do
    if Enum.any?(fields_of.(ref["dataType"]), &(&1["name"] == ref["field"])),
      do: f,
      else: Map.delete(f, "references")
  end

  defp foreign_key(f, _fields_of), do: f

  defp prune_behavior(%{"kind" => "interaction"} = b, entities, relationships, tables) do
    participants =
      case b["participants"] do
        ids when is_list(ids) -> ids |> Enum.filter(&MapSet.member?(entities, &1)) |> Enum.uniq()
        _ -> []
      end

    steps = prune_steps(objects(b["steps"]), MapSet.new(participants), relationships, tables)

    if length(participants) >= 2 and steps != [],
      do: [Map.merge(b, %{"participants" => participants, "steps" => steps})],
      else: []
  end

  defp prune_behavior(%{"kind" => "activity"} = b, entities, _relationships, _tables) do
    b = update_list(b, "nodes", &drop_missing(&1, "performedBy", entities))
    nodes = objects(b["nodes"])
    known = ids(nodes)

    flows =
      for f <- objects(b["flows"]),
          MapSet.member?(known, f["from"]) and MapSet.member?(known, f["to"]),
          do: f

    if Enum.count(nodes, &(&1["kind"] == "initial")) == 1 and length(nodes) >= 2 and flows != [],
      do: [Map.put(b, "flows", flows)],
      else: []
  end

  defp prune_behavior(%{"kind" => "state-machine"} = b, entities, _relationships, tables) do
    b =
      b
      |> drop_missing("subject", tables)
      |> drop_missing("owner", entities)
      |> drop_missing("enumeration", entities)

    known = ids(b["states"])
    states = Enum.map(objects(b["states"]), &drop_missing(&1, "parent", known))

    transitions =
      for t <- objects(b["transitions"]),
          MapSet.member?(known, t["from"]) and MapSet.member?(known, t["to"]),
          do: drop_missing(t, "triggeredBy", entities)

    # A choice with no way out is not a state the system had.
    kept =
      Enum.filter(states, fn s ->
        s["kind"] != "choice" or Enum.any?(transitions, &(&1["from"] == s["id"]))
      end)

    top_initials = Enum.count(kept, &(&1["kind"] == "initial" and not Map.has_key?(&1, "parent")))

    if top_initials == 1 and length(kept) >= 2 and transitions != [],
      do: [Map.merge(b, %{"states" => kept, "transitions" => transitions})],
      else: []
  end

  defp prune_behavior(%{"kind" => "timeline"} = b, entities, _relationships, _tables),
    do: [update_list(b, "items", &drop_missing(&1, "entity", entities))]

  defp prune_behavior(b, _entities, _relationships, _tables), do: [b]

  # Steps between the participants left; a fragment stays while a branch has a step.
  defp prune_steps(steps, participants, relationships, tables) do
    Enum.flat_map(steps, fn
      %{"type" => "fragment"} = s ->
        branches =
          for br <- objects(s["branches"]),
              do:
                Map.put(
                  br,
                  "steps",
                  prune_steps(objects(br["steps"]), participants, relationships, tables)
                )

        if Enum.any?(branches, &(&1["steps"] != [])),
          do: [Map.put(s, "branches", branches)],
          else: []

      s ->
        if MapSet.member?(participants, s["from"]) and MapSet.member?(participants, s["to"]),
          do: [s |> drop_missing("relationship", relationships) |> only_listed("data", tables)],
          else: []
    end)
  end

  # Every ref key of a model, as marks name its elements.
  defp ref_keys(m) do
    prefixed = fn prefix, items -> for x <- objects(items), do: key([prefix, x["id"]]) end

    data_types =
      Enum.flat_map(objects(m["dataTypes"]), fn t ->
        [
          key(["dataType:", t["id"]])
          | for(f <- objects(t["fields"]), do: key(["dataType:", t["id"], "#", f["name"]]))
        ]
      end)

    behaviors =
      Enum.flat_map(objects(m["behaviors"]), fn b ->
        inner = &prefixed.(key([&1, ":", b["id"], ":"]), b[&2])

        steps = if b["kind"] == "interaction", do: step_keys(b, b["steps"]), else: []

        [key(["behavior:", b["id"]])] ++
          steps ++
          inner.("activityNode", "nodes") ++
          inner.("activityFlow", "flows") ++
          inner.("state", "states") ++ inner.("transition", "transitions")
      end)

    (prefixed.("entity:", m["entities"]) ++
       prefixed.("relationship:", m["relationships"]) ++
       data_types ++
       prefixed.("dataRelation:", m["dataRelations"]) ++
       prefixed.("dataFlow:", m["dataFlows"]) ++
       prefixed.("useCase:", m["useCases"]) ++ behaviors)
    |> Enum.reject(&is_nil/1)
    |> MapSet.new()
  end

  defp step_keys(b, steps) do
    Enum.flat_map(objects(steps), fn s ->
      [step_key(b, s) | Enum.flat_map(objects(s["branches"]), &step_keys(b, &1["steps"]))]
    end)
  end

  # A ref key from its parts, or nil when a part is not text.
  defp key(parts), do: if(Enum.all?(parts, &is_binary/1), do: Enum.join(parts))

  defp objects(list) when is_list(list), do: Enum.filter(list, &is_map/1)
  defp objects(_value), do: []

  defp ids(items), do: MapSet.new(objects(items), & &1["id"])

  # A reference to an element that is not in the model goes.
  defp drop_missing(x, key, known) do
    if Map.has_key?(x, key) and not MapSet.member?(known, x[key]),
      do: Map.delete(x, key),
      else: x
  end

  # A list of references keeps those that name an element of the model.
  defp only_listed(x, key, known) do
    case x[key] do
      list when is_list(list) -> Map.put(x, key, Enum.filter(list, &MapSet.member?(known, &1)))
      _ -> x
    end
  end

  defp to_020(doc) do
    doc
    |> Map.put("poneyVersion", "0.2.0")
    |> update_model()
    |> update_presentation()
    |> update_views()
    |> rename_deep(nil)
  end

  defp update_model(%{"model" => model} = doc) when is_map(model) do
    model =
      model
      |> update_list("entities", fn e ->
        update_string(e, "kind", &Map.get(@entity_kinds, &1, &1))
      end)
      |> update_list("dataRelations", fn r ->
        Enum.reduce(["fromCardinality", "toCardinality"], r, fn end_, r ->
          update_string(r, end_, &Map.get(@cardinalities, &1, &1))
        end)
      end)
      |> rename_key("capabilities", "useCases")
      |> update_list("behaviors", &update_behavior/1)

    Map.put(doc, "model", model)
  end

  defp update_model(doc), do: doc

  defp update_behavior(%{"kind" => "process"} = b) do
    nodes = fn n ->
      update_string(n, "kind", &Map.get(%{"start" => "initial", "end" => "final"}, &1, &1))
    end

    b |> Map.put("kind", "activity") |> update_list("nodes", nodes)
  end

  defp update_behavior(%{"kind" => "state-machine"} = b) do
    update_list(b, "states", fn s ->
      update_string(s, "kind", &if(&1 == "normal", do: "state", else: &1))
    end)
  end

  defp update_behavior(b), do: b

  defp update_presentation(%{"presentation" => %{"kinds" => kinds} = p} = doc)
       when is_map(kinds) do
    kinds = Enum.reduce(@entity_kinds, kinds, &rename_kind/2)
    Map.put(doc, "presentation", Map.put(p, "kinds", kinds))
  end

  defp update_presentation(doc), do: doc

  # A kind's style moves to its new name; its old default label too.
  defp rename_kind({from, to}, kinds) do
    case Map.fetch(kinds, from) do
      {:ok, style} -> kinds |> Map.delete(from) |> Map.put(to, relabel(style, @old_labels[from]))
      :error -> kinds
    end
  end

  defp relabel(%{"label" => old} = style, {old, new}), do: Map.put(style, "label", new)
  defp relabel(style, _labels), do: style

  # Views, also those written inside walkthrough scenes.
  defp update_views(doc) do
    doc
    |> update_list("views", &update_view/1)
    |> update_list("walkthroughs", fn w ->
      w
      |> update_map("overview", &update_view/1)
      |> update_list("scenes", fn s -> update_map(s, "view", &update_view/1) end)
    end)
  end

  defp update_view(view) do
    view =
      case view do
        %{"type" => "usecase"} -> rename_key(view, "capabilities", "useCases")
        %{"type" => "activity"} -> rename_key(view, "process", "activity")
        _ -> view
      end

    if view["category"] == "capabilities", do: Map.put(view, "category", "use-cases"), else: view
  end

  # Everywhere: refs "capability:…" become "useCase:…", and the tone "poney" becomes "accent".
  defp rename_deep("capability:" <> rest, _key), do: "useCase:" <> rest
  defp rename_deep("poney", "tone"), do: "accent"
  defp rename_deep(list, key) when is_list(list), do: Enum.map(list, &rename_deep(&1, key))

  defp rename_deep(map, _key) when is_map(map),
    do: Map.new(map, fn {k, v} -> {k, rename_deep(v, k)} end)

  defp rename_deep(value, _key), do: value

  defp update_list(map, key, fun) do
    case map do
      %{^key => list} when is_list(list) ->
        Map.put(map, key, Enum.map(list, &update_item(&1, fun)))

      _ ->
        map
    end
  end

  defp update_item(item, fun) when is_map(item), do: fun.(item)
  defp update_item(item, _fun), do: item

  defp update_map(map, key, fun) do
    case map do
      %{^key => value} when is_map(value) -> Map.put(map, key, fun.(value))
      _ -> map
    end
  end

  defp update_string(map, key, fun) do
    case map do
      %{^key => value} when is_binary(value) -> Map.put(map, key, fun.(value))
      _ -> map
    end
  end

  defp rename_key(map, from, to) do
    case Map.fetch(map, from) do
      {:ok, value} -> map |> Map.delete(from) |> Map.put(to, value)
      :error -> map
    end
  end
end
