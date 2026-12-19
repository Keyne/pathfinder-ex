defmodule Pathfinder.Book.ScoreTest do
  use ExUnit.Case, async: true

  alias Pathfinder.Book.Fallback
  alias Pathfinder.Book.Score

  test "fallback expansions pass the learning criteria for diverse subjects" do
    cases = [
      %{
        title: "Document structure and metadata",
        summary: "The skeleton of the page.",
        subject: "HTML",
        skill_id: 21,
        path: "html/document-structure-and-metadata"
      },
      %{
        title: "Spawn and receive",
        summary: "Messages copy; they do not share.",
        subject: "Elixir"
      },
      %{
        title: "ii–V–I in C",
        summary: "Dm7 to G7 to Cmaj7 with stepwise left-hand motion.",
        subject: "Jazz piano"
      },
      %{
        title: "The factory system",
        summary: "Machines, clocks, and wage labor under one roof.",
        subject: "World history"
      }
    ]

    Enum.each(cases, fn node ->
      l2 = Fallback.expand(node, 2)
      l3 = Fallback.expand(node, 3)
      s2 = Score.score(Map.merge(atomize(l2), %{parent: node.summary, level: 2}))
      s3 = Score.score(Map.merge(atomize(l3), %{parent: l2["body"], level: 3}))
      assert s2.pass, "#{node.title} L2 scored #{inspect(s2)}"
      assert s3.pass, "#{node.title} L3 scored #{inspect(s3)}"
      assert s2.overlap < 0.5
      refute l2["body"] =~ "In this section we will explore"
    end)
  end

  test "fabricated archive claims and doubled words fail the score" do
    scored =
      Score.score(%{
        parent: "Machines, clocks, and wage labor under one roof.",
        body:
          "The factory system concentrates machines and wage labor. " <>
            "The Liverpool Packet landed 412 bales, still preserved in the mill archive. " <>
            "A tightly sequenced sequence of clocks then set the the working day for every hand.",
        example: "Compare a putting-out weaver with a mill hand.",
        pitfalls: ["Listing machines without the labor change."],
        check_question: "Why did steam matter beside a river mill?",
        practice: "Write a causal chain from coal to a city statute.",
        references: ["Factory system"],
        terms: ["wage labor", "time discipline"],
        level: 2
      })

    refute scored.pass
    assert "still preserved" in scored.fabrication
    assert "the" in scored.doubled
  end

  test "filler and repetition fail signal and depth" do
    scored =
      Score.score(%{
        parent: "HTML is the document.",
        body:
          "In this section we will explore HTML is the document. In this section we will explore HTML.",
        example: "",
        pitfalls: [],
        check_question: "",
        practice: "",
        references: [],
        terms: [],
        level: 2
      })

    refute scored.pass
    assert scored.signal < 70
  end

  defp atomize(map) do
    %{
      body: map["body"],
      example: map["example"],
      pitfalls: map["pitfalls"],
      check_question: map["check_question"],
      practice: map["practice"],
      references: map["references"],
      terms: map["terms"]
    }
  end
end
