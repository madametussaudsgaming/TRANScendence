import { useEffect, useState } from "react";

interface HoldButtonProps {
  label: string;
  onConfirm: () => void;
  disabled?: boolean;
  duration?: number;
}

export default function HoldButton({ label, onConfirm, disabled, duration = 3000 }: HoldButtonProps) {
  const [holding, setHolding] = useState(false);

  useEffect(() => {
    if (!holding || disabled) return;
    const timer = window.setTimeout(() => {
      setHolding(false);
      onConfirm();
    }, duration);
    return () => window.clearTimeout(timer);
  }, [holding, disabled, duration]);

  const stop = () => setHolding(false);

  return (
    <button
      className={`danger-button hold-button${holding ? " holding" : ""}`}
      style={{ transitionDuration: holding ? `${duration}ms` : "0ms" }}
      disabled={disabled}
      onPointerDown={() => setHolding(true)}
      onPointerUp={stop}
      onPointerLeave={stop}
      onPointerCancel={stop}
      onKeyDown={(e) => !e.repeat && (e.key === " " || e.key === "Enter") && setHolding(true)}
      onKeyUp={stop}
      onBlur={stop}
    >
      {label}
    </button>
  );
}