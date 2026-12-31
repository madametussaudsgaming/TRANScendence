import { useEffect, useRef } from "react";
import type { EngineState } from "./services/gameApi";

const files = import.meta.glob("./assets/sounds/*.{mp3,ogg,wav}", {
  eager: true,
  query: "?url",
  import: "default",
}) as Record<string, string>;

export type SoundName =
  | "dice" | "buy" | "house" | "money_gain" | "money_loss" | "your_turn"
  | "bid" | "jail" | "bankrupt" | "win" | "error";

let muted = false;
try { muted = localStorage.getItem("muted") === "1"; } catch { }

export function toggleMuted() {
  muted = !muted;
  try { localStorage.setItem("muted", muted ? "1" : "0"); } catch { }
  return muted;
}
export const isMuted = () => muted;

export function playSound(name: SoundName) {
  if (muted) return;
  const path = Object.keys(files).find((p) => p.split("/").pop()?.split(".")[0] === name);
  if (!path) return;
  const audio = new Audio(files[path]);
  audio.volume = 0.6;
  audio.play().catch(() => {});
}

export function useGameSounds(state: EngineState | null) {
  const previous = useRef<EngineState | null>(null);

  useEffect(() => {
    const old = previous.current;
    previous.current = state;
    if (!old || !state) return;

    const me = state.player.id;
    const before = (id: number) => old.players.find((p) => p.id === id);

    const moved = state.players.some((p) => before(p.id) && before(p.id)!.position !== p.position);
    if (moved || (!old.hasRolled && state.hasRolled)) playSound("dice");

    const bought = state.board.some((t, i) => t && t.owner !== null && old.board[i]?.owner !== t.owner);
    if (bought) playSound("buy");
    if (state.board.some((t, i) => t && t.houses > (old.board[i]?.houses ?? 0))) playSound("house");

    const money = state.players.find((p) => p.id === me)?.money ?? 0;
    const oldMoney = before(me)?.money ?? money;
    if (!bought && money > oldMoney) playSound("money_gain");
    if (!bought && money < oldMoney) playSound("money_loss");

    if (state.auction && old.auction && state.auction.currentBid > old.auction.currentBid) playSound("bid");
    if (state.players.some((p) => p.inJail && !before(p.id)?.inJail)) playSound("jail");
    if (state.players.some((p) => p.bankrupt && !before(p.id)?.bankrupt)) playSound("bankrupt");

    if (state.gameOver && !old.gameOver) playSound("win");
    else if (state.currentTurn === me && old.currentTurn !== me) playSound("your_turn");
  }, [state]);
}