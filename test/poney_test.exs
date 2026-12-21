defmodule PoneyTest do
  use ExUnit.Case, async: true

  alias Poney.Fixtures

  defp minimal, do: Fixtures.conformance("valid/minimal.poney")
  defp errors(input), do: for(%{severity: :error} = i <- Poney.check(input), do: i)

  describe "read/1" do
    test "takes JSON text or decoded JSON" do
      assert {:ok, doc} = Poney.read(JSON.encode!(minimal()))
      assert {:ok, ^doc} = Poney.read(minimal())
    end

    test "refuses text that is not JSON" do
      assert {:error, [%Poney.Issue{path: "", message: "The document is not JSON" <> _}]} =
               Poney.read("{")
    end

    test "refuses a member the format does not know, and says where" do
      doc = put_in(minimal(), ["project", "colour"], "red")

      assert {:error, [issue]} = Poney.read(doc)
      assert issue.path == "project.colour"
      assert issue.message == ~s(Unknown member "colour")
      assert issue.hint =~ "Remove"
    end

    test "names the field at fault inside a union, not the union" do
      doc = update_in(minimal(), ["views"], fn [v | rest] -> [Map.put(v, "title", 7) | rest] end)
      assert [%{path: "views.0.title", message: "Expected string, received number"}] = errors(doc)

      doc =
        update_in(minimal(), ["views"], fn [v | rest] -> [Map.put(v, "type", "pie") | rest] end)

      assert [%{path: "views.0.type", hint: "Use one of: " <> _}] = errors(doc)
    end

    test "fills in the defaults: the canonical form" do
      {:ok, doc} = Poney.read(Map.delete(minimal(), "presentation"))
      assert doc.walkthroughs == []
      assert doc.presentation.kinds["service"].shape == "card"
      assert Enum.all?(doc.model.entities, &(&1.tags == [] and &1.ext == %{}))
    end

    test "read!/1 raises with every issue" do
      doc = put_in(minimal(), ["project", "id"], "Not An Id")
      error = assert_raise Poney.InvalidDocumentError, fn -> Poney.read!(doc) end
      assert Exception.message(error) =~ ~s(project.id: "Not An Id" is not an identifier)
    end
  end

  describe "walkthroughs" do
    setup do
      {:ok, doc} = Poney.read(Fixtures.example("kestrel-commerce"))
      %{doc: doc}
    end

    test "scenes point at views by id, also views written inside them", %{doc: doc} do
      ids = MapSet.new(doc.views, & &1.id)

      for w <- doc.walkthroughs, s <- w.scenes, s.view do
        assert is_binary(s.view) and MapSet.member?(ids, s.view)
      end
    end

    test "an excerpt is one hunk of unchanged lines, numbered from its start" do
      doc =
        update_in(minimal(), ["walkthroughs"], fn _ ->
          [
            %{
              "id" => "t",
              "kind" => "tour",
              "title" => "T",
              "summary" => "S",
              "story" => %{"text" => "Why"},
              "scenes" => [
                %{
                  "id" => "s",
                  "title" => "S",
                  "text" => "T",
                  "code" => [%{"path" => "a.ex", "start" => 10, "text" => "a\nb\n"}]
                }
              ]
            }
          ]
        end)

      {:ok, %{walkthroughs: [%{scenes: [%{code: [code]}]}]}} = Poney.read(doc)

      assert [%{lines: [%{kind: "ctx", new: 10, text: "a"}, %{kind: "ctx", new: 11, text: "b"}]}] =
               code.hunks
    end

    test "a mark agrees with the model before the change" do
      doc =
        update_in(
          Fixtures.example("kestrel-commerce"),
          ["walkthroughs", Access.at(0), "marks"],
          fn marks ->
            marks ++
              [
                %{"ref" => "entity:order-db", "state" => "new"},
                %{"ref" => "entity:retry-worker", "state" => "changed"},
                %{"ref" => "state:order-lifecycle:s-failed", "state" => "removed"}
              ]
          end
        )

      messages = Enum.map(errors(doc), & &1.message)
      assert ~s("entity:order-db" is marked new but is in "before") in messages
      assert ~s("entity:retry-worker" is marked changed but is not in "before") in messages

      assert ~s("state:order-lifecycle:s-failed" is marked removed but is in the model) in messages
    end

    test "a change needs the model before it, which is checked as a model" do
      doc = Fixtures.example("kestrel-commerce")
      {before, without} = pop_in(doc, ["walkthroughs", Access.at(0), "before"])

      assert %{path: "walkthroughs.0.before", message: ~s(A change walkthrough needs "before")} in Enum.map(
               errors(without),
               &Map.take(&1, [:path, :message])
             )

      line = %{
        "id" => "r-x",
        "kind" => "calls",
        "source" => "nobody",
        "target" => "order-service",
        "label" => "x"
      }

      broken =
        put_in(
          doc,
          ["walkthroughs", Access.at(0), "before", "relationships"],
          before["relationships"] ++ [line]
        )

      at = "walkthroughs.0.before.relationships.#{length(before["relationships"])}.source"

      assert [%{message: ~s(Unknown entity "nobody"), hint: hint}] =
               Enum.filter(errors(broken), &(&1.path == at))

      assert hint =~ "walkthroughs.0.before.entities"
    end

    test "a line joins the same two elements before the change and after it" do
      doc =
        update_in(
          Fixtures.example("kestrel-commerce"),
          ["walkthroughs", Access.at(0), "before", "behaviors"],
          fn behaviors ->
            Enum.map(behaviors, fn
              %{"id" => "order-lifecycle"} = b ->
                moved = %{
                  "id" => "t-declined",
                  "from" => "s-awaiting",
                  "to" => "s-cancelled",
                  "event" => "Payment declined"
                }

                Map.update!(b, "transitions", &(&1 ++ [moved]))

              b ->
                b
            end)
          end
        )

      assert [issue] =
               Enum.filter(errors(doc), &String.starts_with?(&1.message, ~s("t-declined" joins)))

      assert issue.message ==
               ~s("t-declined" joins "s-awaiting" to "s-cancelled" before the change, and "s-awaiting" to "s-failed" after it)
    end

    test "code is a diff or an excerpt, not both" do
      doc = Fixtures.example("walkthrough")
      [w | _] = doc["walkthroughs"]
      [s | rest] = w["scenes"]

      code = [
        %{
          "path" => "a.ex",
          "start" => 1,
          "text" => "x",
          "hunks" => [%{"lines" => [%{"kind" => "ctx", "text" => "x"}]}]
        }
      ]

      doc =
        Map.put(doc, "walkthroughs", [Map.put(w, "scenes", [Map.put(s, "code", code) | rest])])

      assert [%{path: "walkthroughs.0.scenes.0.code.0", message: "Give \"hunks\"" <> _}] =
               errors(doc)
    end
  end

  describe "the format's versions" do
    test "opens a 0.1.0 document with the current names" do
      old =
        minimal()
        |> Map.put("poneyVersion", "0.1.0")
        |> update_in(["model", "entities"], fn [e | rest] ->
          [Map.put(e, "kind", "module") | rest]
        end)

      assert {:ok, doc} = Poney.read(old)
      assert doc.poney_version == "0.5.0"
      assert hd(doc.model.entities).kind == "component"
      assert Poney.format_version() == "0.5.0"
    end

    for version <- ["0.2.0", "0.3.0"] do
      test "opens a #{version} document by changing its version only" do
        old = Map.put(minimal(), "poneyVersion", unquote(version))

        assert {:ok, doc} = Poney.read(old)
        assert doc.poney_version == "0.5.0"
        assert {:ok, current} = Poney.read(minimal())
        assert %{doc | poney_version: nil} == %{current | poney_version: nil}
      end
    end
  end

  # A 0.4.0 change: a new question in an activity, a removed cache on a map,
  # and a flow marked changed that now ends at the new question.
  defp change_040 do
    entity = &%{"id" => &1, "kind" => &2, "name" => &3, "summary" => ""}
    node = &%{"id" => &1, "kind" => &2, "label" => &3, "performedBy" => &4}
    flow = &%{"id" => &1, "from" => &2, "to" => &3}
    mark = &%{"ref" => &1, "state" => &2}

    %{
      "poneyVersion" => "0.4.0",
      "project" => %{"id" => "imports", "name" => "Imports", "description" => ""},
      "model" => %{
        "entities" => [
          entity.("job", "component", "Import job"),
          entity.("dispatcher", "component", "Dispatcher")
        ],
        "relationships" => [
          %{
            "id" => "r-job-disp",
            "kind" => "calls",
            "source" => "job",
            "target" => "dispatcher",
            "label" => "Advances the chain"
          }
        ],
        "behaviors" => [
          %{
            "kind" => "activity",
            "id" => "run",
            "name" => "One attempt",
            "summary" => "",
            "nodes" => [
              node.("start", "initial", "Start", "job"),
              node.("ready", "decision", "Import ready?", "job"),
              node.("work", "action", "Import it", "job"),
              node.("waited", "decision", "Only waited for the lock?", "job"),
              node.("stop", "final", "Return", "job"),
              node.("adv", "action", "Queue the next import", "dispatcher")
            ],
            "flows" => [
              flow.("f1", "start", "ready"),
              Map.put(flow.("f2", "ready", "work"), "guard", "yes"),
              Map.put(flow.("f3", "ready", "waited"), "guard", "no"),
              Map.put(flow.("f4", "waited", "stop"), "guard", "yes"),
              Map.put(flow.("f5", "waited", "adv"), "guard", "no"),
              flow.("f6", "work", "adv")
            ]
          }
        ]
      },
      "views" => [
        %{
          "id" => "parts",
          "type" => "map",
          "title" => "Parts",
          "description" => "",
          "category" => "overview",
          "entities" => ["job", "dispatcher"]
        }
      ],
      "walkthroughs" => [
        %{
          "id" => "w",
          "title" => "Stop a duplicate",
          "summary" => "",
          "story" => %{"text" => "x", "before" => "a", "after" => "b"},
          "marks" => [
            mark.("activityNode:run:waited", "new"),
            mark.("activityNode:run:stop", "new"),
            mark.("activityFlow:run:f3", "changed"),
            mark.("activityFlow:run:f4", "new"),
            mark.("activityFlow:run:f5", "new"),
            mark.("entity:throttle", "removed"),
            mark.("relationship:r-disp-thr", "removed"),
            Map.put(mark.("entity:job", "changed"), "note", "Can return early.")
          ],
          "removed" => %{
            "entities" => [entity.("throttle", "cache", "Throttle")],
            "relationships" => [
              %{
                "id" => "r-disp-thr",
                "kind" => "calls",
                "source" => "dispatcher",
                "target" => "throttle",
                "label" => "Checks the key"
              }
            ]
          },
          "scenes" => [
            %{
              "id" => "flow",
              "title" => "Flow",
              "text" => "x",
              "view" => %{"type" => "activity", "activity" => "run"}
            },
            %{"id" => "parts", "title" => "Parts", "text" => "x", "view" => "parts"}
          ]
        }
      ]
    }
  end

  describe "upgrading a 0.4.0 change" do
    test "writes the model before the change from the marks and what was removed, and drops a line that loses an end" do
      assert errors(change_040()) == []
      {:ok, %{walkthroughs: [w]}} = Poney.read(change_040())

      assert Enum.map(w.before.entities, & &1.id) == ["job", "dispatcher", "throttle"]
      assert Enum.map(w.before.relationships, & &1.id) == ["r-job-disp", "r-disp-thr"]
      [run] = w.before.behaviors
      assert Enum.map(run.nodes, & &1.id) == ["start", "ready", "work", "adv"]
      # f3 ended at the new question: the model before cannot hold it.
      assert Enum.map(run.flows, & &1.id) == ["f1", "f2", "f6"]
      refute Map.has_key?(hd(elem(Poney.canonical(change_040()), 1)["walkthroughs"]), "removed")
    end

    test "gives each mark the state of the two models, and lists the removed entities in the maps it shows" do
      {:ok, doc} = Poney.read(change_040())
      states = Map.new(hd(doc.walkthroughs).marks, &{&1.ref, &1.state})

      assert %{
               "activityFlow:run:f3" => "new",
               "entity:throttle" => "removed",
               "entity:job" => "changed"
             } = states

      assert Enum.find(doc.views, &(&1.id == "parts")).entities == [
               "job",
               "dispatcher",
               "throttle"
             ]
    end

    test "keeps a tour without a model before it" do
      doc =
        update_in(change_040(), ["walkthroughs", Access.at(0)], fn w ->
          Map.merge(w, %{"kind" => "tour", "marks" => [], "removed" => %{}})
        end)

      {:ok, %{walkthroughs: [w]}} = Poney.read(doc)
      assert w.before == nil
    end
  end

  describe "write/1" do
    test "writes what it read, and reads it back the same" do
      for name <- ~w(kestrel-commerce kestrel-gift-cards tour walkthrough) do
        {:ok, doc} = Poney.read(Fixtures.example(name))
        assert {:ok, text} = Poney.write(doc)
        assert String.ends_with?(text, "}\n")
        assert {:ok, ^doc} = Poney.read(text)
        assert Poney.to_json(doc) == elem(Poney.canonical(Fixtures.example(name)), 1)
      end
    end

    test "keeps every member of every valid conformance document" do
      for %{"file" => file, "valid" => true} <- Fixtures.conformance() do
        json = Fixtures.conformance(file)
        {:ok, doc} = Poney.read(json)
        assert {:ok, text} = Poney.write(doc), file
        assert JSON.decode!(text) == elem(Poney.canonical(json), 1), file
      end
    end

    test "indents by two spaces, members in the format's order" do
      {:ok, doc} = Poney.read(minimal())
      text = Poney.write!(doc)
      assert text =~ ~r/\A\{\n  "poneyVersion": "0\.5\.0",\n  "project": \{\n    "id": /
    end

    test "keeps the data of extensions it does not know" do
      doc = Fixtures.conformance("valid/unknown-optional-extension.poney")
      {:ok, read} = Poney.read(doc)
      assert {:ok, text} = Poney.write(read)
      assert JSON.decode!(text) == elem(Poney.canonical(doc), 1)
    end

    test "refuses to write a document a reader would refuse" do
      {:ok, doc} = Poney.read(minimal())
      [e | rest] = doc.model.entities
      doc = put_in(doc.model.entities, [%{e | parent: "nowhere"} | rest])

      assert {:error, [%{path: "model.entities.0.parent"} | _]} = Poney.write(doc)
      assert_raise Poney.InvalidDocumentError, fn -> Poney.write!(doc) end
    end
  end
end
