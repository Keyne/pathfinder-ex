defmodule Pathfinder.LLM.Scripted do
  @moduledoc false

  @behaviour Pathfinder.LLM

  @impl true
  def configured?(opts), do: Keyword.get(opts, :configured, true)

  @impl true
  def complete(_request, opts) do
    opts |> Keyword.fetch!(:respond) |> then(& &1.())
  end
end
