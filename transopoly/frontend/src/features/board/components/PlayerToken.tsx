import { useContext } from "react";
import { TOKENS, TokenContext } from "./tokens";

interface PlayerTokenProps {
  playerId: number;
  name: string;
}

export default function PlayerToken({ playerId, name }: PlayerTokenProps) {
  const tokenId = useContext(TokenContext)[playerId];
  const token = TOKENS.find((t) => t.id === tokenId) ?? TOKENS[0];

  return <img className="player-token" src={token.image} alt={name} title={name} />;
}