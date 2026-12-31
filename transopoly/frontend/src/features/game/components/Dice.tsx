const faces = import.meta.glob("../../../assets/dice/*.png", {
  eager: true,
  query: "?url",
  import: "default",
}) as Record<string, string>;

export default function Dice({ roll }: { roll?: number[] | null }) {
  if (!roll) return null;

  return (
    <div className="dice" aria-label={`Rolled ${roll.join(" and ")}`}>
      {roll.map((value, index) => {
        const image = faces[`../../../assets/dice/${value}.png`];
        return image ? (
          <img key={index} className="die" src={image} alt={String(value)} />
        ) : (
          <span key={index} className="die">{value}</span>
        );
      })}
    </div>
  );
}