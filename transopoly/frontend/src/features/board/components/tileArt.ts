import go from "../../../assets/ui/go.png";
import luxuryTax from "../../../assets/ui/luxuryTax.png";
import jail from "../../../assets/ui/jailGuy.png";
import goToJail from "../../../assets/ui/goToJail.png";
import freeParking from "../../../assets/ui/freeParking.png";
import chance from "../../../assets/ui/chanceCard.png";
import chance2 from "../../../assets/ui/chanceCard_second.png";
import chance3 from "../../../assets/ui/chanceCard_third.png";
import electric from "../../../assets/ui/electricCompany.png";
import water from "../../../assets/ui/waterworks.png";
import communityChest from "../../../assets/ui/communityChest.png";
import railroad from "../../../assets/ui/railroad.png";
import railroad2 from "../../../assets/ui/railroad_second.png";

export function getTileArt(name: string, type: string, position: number) {
  const n = name.toLowerCase();
  const key = `${n} ${type.toLowerCase()}`.replace(/[^a-z]/g, "");

  if (n.trim() === "go") return go;
  if (key.includes("gotojail")) return goToJail;
  if (key.includes("jail")) return jail;
  if (key.includes("parking")) return freeParking;
  if (key.includes("luxury")) return luxuryTax;
  if (key.includes("chance")) return position < 15 ? chance : position < 30 ? chance2 : chance3;
  if (key.includes("community")) return communityChest;
  if (key.includes("electric")) return electric;
  if (key.includes("water")) return water;
  if (key.includes("railroad") || key.includes("station")) {
    return position % 20 === 5 ? railroad : railroad2;
  }
  return undefined;
}