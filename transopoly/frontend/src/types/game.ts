export interface GameBoardTile {
	position: number;
	name: string;
	type: string;
	group: string | null;
	price: number | null;
	owner: number | null;
	houses: number;
	mortgaged: boolean;
}

export interface PendingAction {
	type: string;
	playerId?: number;
	position?: number;
	amount?: number;
	creditorId?: number | null;
	reason?: string;
	shortfall?: number;
	canPay?: boolean;
	[key: string]: unknown;
}

export interface AuctionState {
	position: number;
	currentBid: number;
	highestBidder: number | null;
	activeBidders: number[];
}

export interface TradeOffer {
	tradeId: number;
	fromPlayerId: number;
	toPlayerId: number;
	offerProperties: number[];
	requestProperties: number[];
	offerMoney: number;
	requestMoney: number;
	offerJailCards: number;
	requestJailCards: number;
}

export interface GameState {
	currentTurn: number;
	hasRolled: boolean;
	doubleStreak: number;
}