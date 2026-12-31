
import boardData from "../data/board.json";
import type { BoardTileData } from "../types";
import type {
  EnginePlayer,
  EngineBoardTile,
} from "../../../services/gameApi";
import BoardTile from "./BoardTile";
import "./Board.css";

import boardImage from "../../../assets/board/tran_board.png";
import chanceFrame from "../../../assets/board/chanceCardFrame.png";
import communityChestFrame from "../../../assets/board/communityChestFrame.png";
import transopolyLogo from "../../../assets/board/transopolyLogo.png";

interface BoardProps {
  players: EnginePlayer[];
  boardState: (EngineBoardTile | null)[];
}

function getTilePosition(position: number) {
  if (position <= 10) {
    return { row: 11, col: 11 - position };
  }

  if (position <= 20) {
    return { row: 21 - position, col: 1 };
  }

  if (position <= 30) {
    return { row: 1, col: position - 19 };
  }

  return { row: position - 29, col: 11 };
}

const tiles = boardData.tiles as BoardTileData[];

export default function Board({ players, boardState }: BoardProps) {
  return (
    <div
      className="board"
      style={{ backgroundImage: `url(${boardImage})` }}
    >
      {tiles.map((tile) => {
        const { row, col } = getTilePosition(tile.position);
        const liveTile = boardState[tile.position] ?? null;
        const playersHere = players.filter(
          (player) => player.position === tile.position && !player.bankrupt
        );

        return (
          <div
            key={tile.position}
            className="board-cell"
            style={{
              gridRow: row,
              gridColumn: col,
            }}
          >
            <BoardTile
              tile={tile}
              liveTile={liveTile}
              playersHere={playersHere}
              players={players}
            />
          </div>
        );
      })}

      <img
        className="board-overlay chance-frame"
        src={chanceFrame}
        alt=""
      />

      <img
        className="board-overlay community-chest-frame"
        src={communityChestFrame}
        alt=""
      />

      <div className="board-center">
        <img
          className="board-logo"
          src={transopolyLogo}
          alt="Transopoly"
        />
      </div>
    </div>
  );
}
