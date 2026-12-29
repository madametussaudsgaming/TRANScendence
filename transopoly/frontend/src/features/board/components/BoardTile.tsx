import type { BoardTileData } from "../types";

interface BoardTileProps {
	tile: BoardTileData;
}

const groupColors: Record<string, string> = {
	brown: "#955436",
	lightblue: "#87CEEB",
	pink: "#D66BA0",
	orange: "#E99B38",
	red: "#D94343",
	yellow: "#E8D34F",
	green: "#389B60",
	darkBlue: "#3655A5",
};

export default function BoardTile({tile}: BoardTileProps) {
	const color = tile.group ? groupColors[tile.group] : undefined;

	return (
		<div className={`board-tile tile-${tile.type}`}>
			{color && (
				<div className="tile-color" style={{backgroundColor: color}}/>
			)}

			<span className="tile-position">
				{tile.position}
			</span>

			<span className="tile-name">
				{tile.position}
			</span>

			{tile.price !== undefined && (
				<span className="tile-price">
					${tile.price}
				</span>
			)}

			{tile.amount !== undefined && (
				<span className="tile-price">
					${tile.amount}
				</span>
			)}
		</div>
	);
}