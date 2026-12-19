defmodule Pathfinder.Book.EvalTest do
  use ExUnit.Case, async: false

  alias Pathfinder.Book.Eval

  test "the dataset loads from the application priv directory" do
    path = Eval.dataset_path()
    assert File.exists?(path)
    assert String.ends_with?(path, "priv/eval_book.json")
    assert {:ok, cases} = Eval.load()
    assert length(cases) == 4
    assert Enum.any?(cases, &(&1.id == "jazz-iiv"))
  end

  test "fallback eval scores every committed case" do
    out =
      Path.join(System.tmp_dir!(), "eval-book-#{System.unique_integer([:positive])}.json")

    on_exit(fn -> File.rm(out) end)

    assert {:ok, report} = Eval.run(provider: :fallback, out: out)
    assert report.prompt_version == "book_expand.v3"
    assert report.failed == 0
    assert report.passed == 4
    assert File.exists?(out)
  end

  test "a missing dataset is reported instead of crashing" do
    missing = Path.join(System.tmp_dir!(), "missing-eval-book.json")
    refute File.exists?(missing)
    assert {:error, :malformed_dataset} = Eval.load(missing)
    assert {:error, :malformed_dataset} = Eval.run(dataset: missing, provider: :fallback)
  end
end
