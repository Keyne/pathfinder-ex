defmodule Pathfinder.EvalTest do
  use ExUnit.Case, async: true

  alias Pathfinder.Eval

  test "the committed dataset has 5 to 10 catalog goals" do
    assert {:ok, cases} = Eval.load()
    assert length(cases) in 5..10
    assert Enum.all?(cases, &(&1.expected_skill_ids != []))
    assert Enum.any?(cases, &(&1.goal =~ "React"))
  end

  test "a short dataset is rejected" do
    path = Path.join(System.tmp_dir!(), "eval-short-#{System.unique_integer([:positive])}.json")
    File.write!(path, ~s({"cases":[{"id":"a","goal":"Learn SQL","expected_skill_ids":[92]}]}))
    on_exit(fn -> File.rm(path) end)

    assert {:error, :case_count} = Eval.load(path)
  end

  test "scoring requires expected ids, known ids, and closed prerequisites" do
    row = %{id: "react", goal: "Become a React developer", expected_skill_ids: [9]}

    scored = Eval.score(row, [9])
    assert scored.pass
    assert 21 in scored.path_ids
    assert 7 in scored.path_ids
    assert scored.missing_prereqs == []

    missing = Eval.score(row, [21])
    refute missing.pass
    assert missing.missing_expected == [9]

    unknown = Eval.score(row, [9, 999_999])
    refute unknown.pass
    assert unknown.unknown_skill_ids == [999_999]
  end

  test "a missing key prints instructions and does not invent a result" do
    assert {:error, :missing_key, message} = Eval.run(api_key: nil)
    assert message =~ "XAI_API_KEY"
    assert message =~ "does not invent"
    refute message =~ "Passed:"
  end

  test "a stubbed Grok run scores goals and writes usage" do
    out =
      Path.join(System.tmp_dir!(), "eval-out-#{System.unique_integer([:positive])}.json")

    on_exit(fn -> File.rm(out) end)

    http = fn req ->
      prompt = get_in(req.body, [:messages, Access.at(1), :content]) || ""
      goal = prompt |> String.split("Goal: ") |> List.last() |> to_string()

      ids =
        cond do
          goal =~ "React" -> [9]
          goal =~ "Django" -> [57]
          goal =~ "Node.js" -> [33, 377]
          goal =~ "PostgreSQL" -> [14]
          goal =~ "Kubernetes" -> [13, 88]
          goal =~ "TypeScript" -> [26]
          goal =~ "Android" -> [110]
          goal =~ "FastAPI" -> [430]
          true -> [233]
        end

      content = Jason.encode!(%{"skill_ids" => ids, "note" => "ok"})

      {:ok,
       %{
         status: 200,
         body: %{
           "choices" => [%{"message" => %{"content" => content}}],
           "usage" => %{
             "prompt_tokens" => 10,
             "completion_tokens" => 5,
             "total_tokens" => 15
           }
         }
       }}
    end

    assert {:ok, report} =
             Eval.run(
               api_key: "test-key",
               http: http,
               timeout_ms: 1_000,
               retry_delay_ms: 0,
               out: out
             )

    assert report.prompt_version == "resolve_goal.v1"
    assert report.failed == 0
    assert report.passed == 8
    assert File.exists?(out)

    saved = out |> File.read!() |> Jason.decode!()
    assert saved["prompt_version"] == "resolve_goal.v1"
    assert hd(saved["cases"])["usage"]["total_tokens"] == 15
    assert hd(saved["cases"])["pass"] == true
  end
end
