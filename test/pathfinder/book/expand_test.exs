defmodule Pathfinder.Book.ExpandTest do
  use ExUnit.Case, async: true

  alias Pathfinder.Book.Expand
  alias Pathfinder.Book.Fallback

  @jazz_parent "Dm7 to G7 to Cmaj7 with stepwise left-hand motion."

  test "a short jazz summary can expand into a longer article that reuses domain nouns" do
    payload = %{
      "level" => 2,
      "body" => genuine_jazz_expansion(),
      "example" => "Left hand: Dm7 as C-F, G7 as B-F, Cmaj7 as B-E.",
      "pitfalls" => ["Rooting every chord so the guide tones never appear."],
      "check_question" => "Which two notes tell you G7 is dominant?",
      "practice" => "",
      "references" => ["Voice leading"],
      "terms" => ["shell voicing", "guide tones"],
      "wikipedia" => ["Voice leading"]
    }

    assert {:ok, article} = Expand.validate(payload, level: 2, parent: @jazz_parent)
    assert article.body =~ "Shell voicings"
    assert String.length(article.body) > 500
  end

  test "a lazy paraphrase of a short parent summary is rejected" do
    payload = %{
      "level" => 2,
      "body" => lazy_jazz_paraphrase(),
      "example" => "",
      "pitfalls" => [],
      "check_question" => "",
      "practice" => "",
      "references" => [],
      "terms" => [],
      "wikipedia" => []
    }

    assert {:error, :repeats_parent} = Expand.validate(payload, level: 2, parent: @jazz_parent)
  end

  test "fallback expansions still pass for the eval subjects" do
    cases = [
      %{
        title: "ii–V–I in C",
        summary: @jazz_parent,
        subject: "Jazz piano"
      },
      %{
        title: "Document structure and metadata",
        summary: "The skeleton of the page: doctype, root, and the metadata in head.",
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
        title: "The factory system",
        summary: "Machines, clocks, and wage labor under one roof.",
        subject: "World history"
      },
      %{
        title: "Photosynthesis",
        summary: "Light splits water and stores sugar.",
        subject: "Biology"
      },
      %{
        title: "Character encoding",
        summary: "UTF-8 is declared early so the bytes become the characters you typed.",
        subject: "HTML",
        skill_id: 21,
        path: "html/document-structure-and-metadata/character-encoding"
      }
    ]

    Enum.each(cases, fn node ->
      l2 = Fallback.expand(node, 2)
      l3 = Fallback.expand(node, 3)
      assert {:ok, _} = Expand.validate(l2, level: 2, parent: node.summary)
      assert {:ok, _} = Expand.validate(l3, level: 3, parent: l2["body"])
    end)

    encoding =
      Fallback.expand(
        %{
          title: "Character encoding",
          summary: "UTF-8 is declared early so the bytes become the characters you typed.",
          subject: "HTML",
          skill_id: 21,
          path: "html/document-structure-and-metadata/character-encoding"
        },
        2
      )

    assert encoding["example"] =~ "charset"
    refute encoding["example"] =~ "<!DOCTYPE html>"
  end

  defp genuine_jazz_expansion do
    """
    A ii–V–I in C is a voice-leading problem before it is a list of chord names. \
    Shell voicings put the 3rd and 7th in the left hand so the right hand can keep \
    a sparse upper structure. From Dm7 the left hand can hold C and F; G7 then \
    keeps F while B drops in as the leading tone; Cmaj7 settles on B and E. \
    That half-step and whole-step motion is why the progression feels directed \
    rather than like three unrelated grips. Count the form, keep common tones, \
    and listen for the guide-tone line D–D–E or F–F–E while the shells change. \
    If the 3rd and 7th disappear, the quality of each chord becomes a guess, \
    even when the roots are correct. Practice the shift slowly until the left \
    hand barely moves, then add a right-hand melody that targets chord tones \
    on the strong beats. The same map later supports tritone substitution, \
    because G7 and D-flat7 share those guide tones.
    """
  end

  defp lazy_jazz_paraphrase do
    """
    Dm7 to G7 to Cmaj7 with stepwise left-hand motion. \
    The ii-V-I is Dm7 to G7 to Cmaj7 with stepwise left-hand motion. \
    Practice Dm7 to G7 to Cmaj7 with stepwise left-hand motion each day. \
    Dm7 to G7 to Cmaj7 with stepwise left-hand motion is the whole idea. \
    Keep Dm7 to G7 to Cmaj7 with stepwise left-hand motion in the left hand. \
    Repeat Dm7 to G7 to Cmaj7 with stepwise left-hand motion until it feels easy.
    """
  end
end
