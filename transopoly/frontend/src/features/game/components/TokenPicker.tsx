import { useContext } from "react";
import { TOKENS, TokenContext } from "../../board/components/tokens";

interface TokenPickerProps {
  myPlayerId?: number;
  disabled: boolean;
  onPick: (tokenId: string) => void;
}

export default function TokenPicker({ myPlayerId, disabled, onPick }: TokenPickerProps) {
  const assigned = useContext(TokenContext);
  const mine = myPlayerId === undefined ? undefined : assigned[myPlayerId];
  const taken = new Set(Object.values(assigned));

  return (
    <div>
      <h3 className="lobby-section-title">Choose your character</h3>
      <div className="token-picker">
        {TOKENS.map((token) => (
          <button
            key={token.id}
            className={token.id === mine ? "token-option selected" : "token-option"}
            aria-pressed={token.id === mine}
            disabled={disabled || (taken.has(token.id) && token.id !== mine)}
            onClick={() => onPick(token.id)}
          >
            <img src={token.image} alt="" />
            {token.name}
          </button>
        ))}
      </div>
    </div>
  );
}