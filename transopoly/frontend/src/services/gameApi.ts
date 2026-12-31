const API_URL = "/api";

async function request<T>(
  endpoint: string,
  options: RequestInit = {}
): Promise<T> {
  const response = await fetch(`${API_URL}${endpoint}`, {
    ...options,
    credentials: "include",
    headers: {
      "Content-Type": "application/json",
      ...options.headers,
    },
  });

  const data = await response.json();

  if (!response.ok) {
    throw new Error(
      data.error ||
      data.errors?.join(", ") ||
      "Something went wrong."
    );
  }

  return data as T;
}

export interface EnginePlayer {
  id: number;
  name: string;
  position: number;
  money: number;
  bankrupt: boolean;
  properties: number[];
  inJail: boolean;
  getOutOfJailCards: number;
}

export interface EngineBoardTile {
  position: number;
  name: string;
  type: string;
  group: string | null;
  price: number | null;
  owner: number | null;
  houses: number;
  mortgaged: boolean;
}

export interface EngineState {
  currentTurn: number;
  hasRolled: boolean;
  doubleStreak: number;
  lastRoll?: [number, number] | null;
  gameOver: boolean;
  winnerId: number | null;
  pendingAction: {
  	type: string;
  	position?: number;
  	playerId?: number;
  	[key: string]: unknown;
  } | null;
  auction: {
    position: number;
    currentBid: number;
    highestBidder: number | null;
    activeBidders: number[];
  } | null;
  players: EnginePlayer[];
  player: EnginePlayer;
  board: (EngineBoardTile | null)[];
}

export interface GameStateResponse {
  success: boolean;
  state: EngineState;
  status: string;
}

export interface GameActionResponse {
  success: boolean;
  result?: unknown;
  state?: EngineState;
  error?: string;
}

export interface GameSession {
  id: number;
  host: string;
  playerCount: number;
  full: boolean;
  joined: boolean;
}

export interface LobbyPlayer {
  userId: number;
  playerId: number;
  username: string;
  ready: boolean;
  token?: string | null;
}

export interface Lobby {
  id: number;
  status: string;
  hostId: number;
  winnerId: number | null;
  canStart: boolean;
  players: LobbyPlayer[];
}

export const gameApi = {
  list: () =>
    request<GameSession[]>("/game_sessions"),

  mine: () =>
    request<{ id: number; status: string }[]>("/game_sessions/mine"),

  show: (gameId: number) =>
    request<Lobby>(`/game_sessions/${gameId}`),

  create: () =>
    request<{ success: boolean; gameId: number }>("/game_sessions", {
      method: "POST",
    }),

  join: (gameId: number) =>
    request<{ success: boolean; playerId: number }>(
      `/game_sessions/${gameId}/join`,
      { method: "POST" }
    ),

  leave: (gameId: number) =>
    request<{ success: boolean }>(
      `/game_sessions/${gameId}/leave`,
      { method: "POST" }
    ),

  close: (gameId: number) =>
    request<{ success: boolean }>(
      `/game_sessions/${gameId}`,
      { method: "DELETE" }
    ),

  ready: (gameId: number) =>
  	request<{ success: boolean; ready: boolean; canStart: boolean }>(
  	  `/game_sessions/${gameId}/ready`,
  	  { method: "POST" }
  	),

  chooseToken: (gameId: number, token: string) =>
    request<{ success: boolean }>(`/game_sessions/${gameId}/token`, {
      method: "POST",
      body: JSON.stringify({ token }),
    }),

  start: (gameId: number) =>
    request<{ success: boolean; gameId: number; pythonGameId: string }>(
      `/game_sessions/${gameId}/start`,
      { method: "POST" }
    ),
  
  state: (gameId: number) =>
    request<GameStateResponse>(`/game_sessions/${gameId}/state`),
  
  play: (
  gameId: number,
  action: string,
  params: { position?: number; amount?: number } = {}) =>
  request<GameActionResponse>(`/game_sessions/${gameId}/play`, {
    method: "POST",
    body: JSON.stringify({
      game_action: { action, ...params },
    }),
  }),
};