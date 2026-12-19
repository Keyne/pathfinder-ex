defmodule Pathfinder.FailingFallback do
  @moduledoc false

  @behaviour Pathfinder.LLM

  @impl true
  def configured?(_opts), do: true

  @impl true
  def complete(_request, _opts), do: {:error, :timeout}
end
