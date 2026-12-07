defmodule Pathfinder.Topics.DeepenTest do
  use ExUnit.Case, async: false

  alias Pathfinder.LLM.CircuitBreaker
  alias Pathfinder.LLM.Fallback
  alias Pathfinder.LLM.Router
  alias Pathfinder.LLM.Scripted
  alias Pathfinder.Topics.Deepen

  test "repairs duplicates and long text, and rejects a short list" do
    long = String.duplicate("a", 100)

    assert {:ok, %{children: children, detail: detail}} =
             Deepen.validate(%{
               "detail" => String.duplicate("d", 800),
               "children" => [
                 %{"name" => "  Terms ", "summary" => "Name the words."},
                 %{"name" => "terms", "summary" => "Duplicate."},
                 %{"name" => long, "summary" => "A long name is clipped."},
                 %{"name" => "", "summary" => "Dropped."},
                 %{"name" => "Example", "summary" => "Walk one example."},
                 %{"name" => "Extra", "summary" => "A sixth child is dropped."},
                 "nope"
               ]
             })

    assert String.length(detail) == 600
    assert length(children) == 4
    assert Enum.map(children, & &1.name) |> Enum.take(2) == ["Terms", String.slice(long, 0, 80)]
    assert hd(children).slug == "terms"
    assert hd(children).wikipedia == []

    assert {:ok, %{children: [with_wiki | _]}} =
             Deepen.validate(%{
               "detail" => "A closer look at the cascade.",
               "children" => [
                 %{
                   "name" => "Specificity",
                   "summary" => "A class beats an element.",
                   "wikipedia" => ["CSS", " css ", "Specificity (CSS)", "", 3, "Cascade"]
                 },
                 %{"name" => "Source order", "summary" => "The later rule wins a tie."},
                 %{"name" => "Importance", "summary" => "Important is a last resort."}
               ]
             })

    assert with_wiki.wikipedia == ["CSS", "Specificity (CSS)", "Cascade"]

    assert {:error, :too_few} =
             Deepen.validate(%{
               "detail" => "Only one.",
               "children" => [%{"name" => "Only", "summary" => "Too few."}]
             })

    assert {:ok, %{children: kept}} =
             Deepen.validate(
               %{
                 "detail" => "A closer look.",
                 "children" => [
                   %{"name" => "Document skeleton", "summary" => "Repeats an ancestor."},
                   %{"name" => "missing doctype pitfall", "summary" => "Repeats a sibling."},
                   %{"name" => "Public identifier", "summary" => "The public id names the DTD."},
                   %{"name" => "System identifier", "summary" => "The system id is a URL."}
                 ]
               },
               forbidden: ["Document Skeleton", "Missing Doctype Pitfall"]
             )

    assert Enum.map(kept, & &1.name) == ["Public identifier", "System identifier"]

    assert {:error, :too_few} =
             Deepen.validate(
               %{
                 "detail" => "A closer look.",
                 "children" => [
                   %{"name" => "Document skeleton", "summary" => "Ancestor."},
                   %{"name" => "Missing Doctype Pitfall", "summary" => "Sibling."},
                   %{"name" => "Only one left", "summary" => "Not enough."}
                 ]
               },
               forbidden: ["Document skeleton", "Missing Doctype Pitfall"]
             )

    assert {:error, :malformed_json} = Deepen.validate("not-json")
  end

  test "a timeout falls back to the template and does not claim to be Grok" do
    request = %{
      purpose: :deepen,
      prompt: "deeper",
      node_name: "Headings",
      depth: 3
    }

    assert {:ok, %{provider: :fallback, reason: :invalid, data: rejected}} =
             Router.complete(request, router([{:ok, %{"nope" => true}}]))

    assert rejected.detail =~ "not a Grok answer"

    assert {:ok, %{provider: :fallback, reason: :timeout, data: data}} =
             Router.complete(request, router([{:error, :timeout}]))

    assert length(data.children) == 3
    assert data.detail =~ "not a Grok answer"
    assert data.detail =~ "Headings"

    assert {:ok, payload} = Fallback.complete(request, [])
    assert payload["detail"] =~ "template"
    assert Enum.map(payload["children"], & &1["name"]) == ["Terms", "Example", "Pitfalls"]
  end

  defp router(responses) do
    name = :"deepen_breaker_#{System.unique_integer([:positive])}"

    start_supervised!(
      Supervisor.child_spec({CircuitBreaker, name: name, failure_threshold: 3, reset_ms: 60_000},
        id: name
      )
    )

    respond = fn ->
      [next | rest] = Process.get(:responses)
      Process.put(:responses, rest)
      next
    end

    Process.put(:responses, responses)

    [
      providers: [{:grok, Scripted}],
      provider_opts: %{grok: [respond: respond]},
      breaker: name
    ]
  end
end
