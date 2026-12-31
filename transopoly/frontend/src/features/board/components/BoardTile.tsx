import type { BoardTileData } from "../types";
import type { EnginePlayer, EngineBoardTile } from "../../../services/gameApi";
import PlayerToken from "./PlayerToken";
import { getTileArt } from "./tileArt";

interface BoardTileProps {
  tile: BoardTileData;
  liveTile: EngineBoardTile | null;
  playersHere: EnginePlayer[];
  players: EnginePlayer[];
}

const STRIP_SIDES = ["bottom", "left", "top", "right"];

export default function BoardTile({ tile, liveTile, playersHere, players }: BoardTileProps) {
  const isProperty = Boolean(tile.group);
  const art = getTileArt(tile.name, tile.type, tile.position);
  const owner = players.find((p) => p.id === liveTile?.owner);
  const strip = isProperty ? `strip-${STRIP_SIDES[Math.floor(tile.position / 10)]}` : "";
  const cost = tile.price ?? tile.amount;

  return (
    <div className={`board-tile ${strip}`}>
      {art && <img className="tile-art" src={art} alt="" />}
      {!isProperty && !art && <span className="tile-name">{tile.name}</span>}
      {cost != null && <span className="tile-price">${cost}</span>}

      {owner && (
        <span className="tile-owner">
          <PlayerToken playerId={owner.id} name={`Owned by ${owner.name}`} />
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
            <PlayerToken key={player.id} playerId={player.id} name={player.name} />
          ))}
        </div>
      )}
    </div>
  );
}