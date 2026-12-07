defmodule Pathfinder.LLM.Scripted do
  @moduledoc false

  @behaviour Pathfinder.LLM

  @impl true
  def configured?(opts), do: Keyword.get(opts, :configured, true)

  @impl true
  def complete(request, opts) do
    respond = Keyword.fetch!(opts, :respond)

    if is_function(respond, 1), do: respond.(request), else: respond.()
  end
end
