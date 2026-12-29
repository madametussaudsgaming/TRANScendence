/* ************************************************************************** */
/*                                                                            */
/*                                                        :::      ::::::::   */
/*   types.ts                                           :+:       :+:    :+:  */
/*                                                    +:+ +:+         +:+     */
/*   By: alechin <alechin@student.42kl.edu.my>      +#+  +:+       +#+        */
/*                                                +#+#+#+#+#+   +#+           */
/*   Created: 2026/12/14 19:30:37 by alechin           #+#    #+#             */
/*   Updated: 2026/12/14 19:30:41 by alechin          ###   ########.fr       */
/*                                                                            */
/* ************************************************************************** */

// WRITTEN BY FURIZALEX [ALECHIN]

export type PropertyGroup =
 | "brown"
 | "lightblue"
 | "pink"
 | "orange"
 | "red"
 | "yellow"
 | "green"
 | "darkblue";

export type TileType =
 | "go"
 | "property"
 | "communityChest"
 | "tax"
 | "railroad"
 | "chance"
 | "jail"
 | "utility"
 | "freeParking"
 | "goToJail";

export interface BoardTileData {
	position: number;
	type: TileType;
	name: String;

	price?: number;
	group?: PropertyGroup;
	rentLevels?: number[];
	houseCost?: number;
	mortgageValue?: number;
	amount?: number;
}

export interface BoardData {
	board_size: number,
	tiles: BoardTileData[];
}

export interface TileState {
	position: number;
	owner: number | null;
	houses: number;
	mortgaged: boolean;
}