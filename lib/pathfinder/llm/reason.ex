defmodule Pathfinder.LLM.Reason do
  @moduledoc """
  Short sentence for why a fallback answered.

  The LiveView shows this next to the provider badge so a failed model
  call is visible without reading logs.
  """

  @spec text(atom(), atom() | nil) :: String.t() | nil
  def text(:fallback, :outage), do: "Fell back because the LLM outage is on."
  def text(:fallback, :timeout), do: "Fell back because the model timed out."
  def text(:fallback, :http), do: "Fell back because the model returned a server error."
  def text(:fallback, :invalid), do: "Fell back because the model response was not usable."
  def text(:fallback, :open_circuit), do: "Fell back because the provider circuit is open."
  def text(:fallback, _other), do: "Fell back because no model is configured."
  def text(_provider, _reason), do: nil
end
