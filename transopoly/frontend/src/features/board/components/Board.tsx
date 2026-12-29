import boardData from "../data/board.json";
import type { boardTileData } from "../types";
import BoardTile from "./BoardTile"
import "../Board.css";

function getTilePosition(position: number) {
	if (position <= 10) {
		return {
			row: 11,
			col: 11 - position,
		};
	}
	if (position <= 20) {
		return {
			row: 21 - position,
			col: 1,
		}
	}
	if (position <= 30) {
		return {
			row: 1,
			col: position - 19,
		}
	}
	return {
		row: position - 29,
		col: 11,
	}
}

export default function Board() {
	return (
		<div className="board">
			{boardData.tiles.map((tile: BoardTileData) => {
				const { row, col } = getTilePosition(tile.position);

				return (
					<div
						key={tile.position}
						className="board-cell"
						style={{
							gridRow: col,
							gridColumn: col,
						}}
					>
					<BoardTile tile={tile}/>
					</div>
				);
			})}
			<div className="board-center">
				<h1>TRANSOPOLY</h1>
				<p>Game Board</p>
			</div>
		</div>
	);
}