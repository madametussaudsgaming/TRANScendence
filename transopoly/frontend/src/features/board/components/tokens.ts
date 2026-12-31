import { createContext } from "react";
import matpat from "../../../assets/tokens/Hero/tran_matpat.png";
import zsg from "../../../assets/tokens/Hero/tran_zsg.png";
import chazington from "../../../assets/tokens/Hero/tran_chazington.png";
import jaiden from "../../../assets/tokens/Hero/tran_jaiden.png";
import zohran from "../../../assets/tokens/Hero/tran_zohran.png";
import kirk from "../../../assets/tokens/Dark/tran_kirk.png";
import pat from "../../../assets/tokens/Dark/tran_pat.png";
import soot from "../../../assets/tokens/Dark/tran_soot.png";
import cmc from "../../../assets/tokens/Dark/tran_cmc.png";
import greekTragedy from "../../../assets/tokens/Dark/tran_greekTragedy.png";

export const TOKENS = [
  { id: "matpat", name: "MatPat", image: matpat },
  { id: "kirk", name: "Kirk", image: kirk },
  { id: "zsg", name: "ZSG", image: zsg },
  { id: "pat", name: "Pat", image: pat },
  { id: "chazington", name: "Chazington", image: chazington },
  { id: "soot", name: "Soot", image: soot },
  { id: "jaiden", name: "Jaiden", image: jaiden },
  { id: "cmc", name: "CMC", image: cmc },
  { id: "zohran", name: "Zohran", image: zohran },
  { id: "greekTragedy", name: "Greek Tragedy", image: greekTragedy },
];

type Seat = { playerId: number; token?: string | null };

export function assignTokens(players: Seat[]) {
  const taken = new Set(players.map((p) => p.token));
  const spare = TOKENS.filter((t) => !taken.has(t.id));
  const assigned: Record<number, string> = {};
  players.forEach((p) => {
    assigned[p.playerId] = p.token || spare.shift()!.id;
  });
  return assigned;
}

export const TokenContext = createContext<Record<number, string>>({});