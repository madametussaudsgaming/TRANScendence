import type { BoardTileData } from "../types";
import type {
  EnginePlayer,
  EngineBoardTile,
} from "../../../services/gameApi";

interface BoardTileProps {
  tile: BoardTileData;
  liveTile: EngineBoardTile | null;
  playersHere: EnginePlayer[];
}

const groupColors: Record<string, string> = {
  brown: "#955436",
  lightblue: "#87CEEB",
  pink: "#D66BA0",
  orange: "#E99B38",
  red: "#D94343",
  yellow: "#E8D34F",
  green: "#389B60",
  darkblue: "#3655A5",
};

export default function BoardTile({
  tile,
  liveTile,
  playersHere,
}: BoardTileProps) {
  const color = tile.group
    ? groupColors[tile.group.toLowerCase()]
    : undefined;

  return (
    <div className={`board-tile tile-${tile.type}`}>
      {color && (
        <div
          className="tile-color"
          style={{ backgroundColor: color }}
        />
      )}

      <span className="tile-position">{tile.position}</span>
      <span className="tile-name">{tile.name}</span>

      {tile.price !== undefined && (
        <span className="tile-price">${tile.price}</span>
      )}

      {tile.amount !== undefined && (
        <span className="tile-price">${tile.amount}</span>
      )}

      {liveTile?.owner !== null && liveTile?.owner !== undefined && (
        <span className="tile-owner">
          Owned by P{liveTile.owner}
        </span>
      )}

      {liveTile && liveTile.houses > 0 && (
        <span className="tile-houses">
          {liveTile.houses} house{liveTile.houses > 1 ? "s" : ""}
        </span>
      )}

      {playersHere.length > 0 && (
        <div className="tile-players">
          {playersHere.map((player) => (
            <span
              key={player.id}
              className={`player-token player-token-${(player.id - 1) % 4}`}
              title={player.name}
            >
              {player.name.slice(0, 1).toUpperCase()}
            </span>
          ))}
        </div>
      )}
    </div>
  );
}
