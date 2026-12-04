defmodule Pathfinder.Learners.SkillCheck do
  @moduledoc false

  alias Pathfinder.Catalog

  def validate_known(changeset) do
    Ecto.Changeset.validate_change(changeset, :skill_id, fn :skill_id, id ->
      if Catalog.known?(id), do: [], else: [skill_id: "is not in the catalog"]
    end)
  end
end
