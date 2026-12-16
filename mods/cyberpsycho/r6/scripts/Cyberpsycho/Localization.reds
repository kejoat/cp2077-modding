// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// v0.3.0 (issue #99): texts of the new item Items.CyberpsychoImmunosuppressant
// (psychosis.yaml). Its displayName / localizedDescription are secondary
// localization keys; Codeware's localization system asks every
// ModLocalizationProvider for them (English for every language). Without
// Codeware the item shows no name; nothing else depends on it.

module Cyberpsycho

@if(ModuleExists("Codeware.Localization"))
import Codeware.Localization.*

@if(ModuleExists("Codeware.Localization"))
public class CPLocalizationProvider extends ModLocalizationProvider {
  public func GetPackage(language: CName) -> ref<ModLocalizationPackage> {
    // Other languages get the English texts through the fallback.
    if Equals(language, n"en-us") {
      return new CPLocalizationEnglish();
    }
    return null;
  }

  public func GetFallback() -> CName {
    return n"en-us";
  }
}

@if(ModuleExists("Codeware.Localization"))
public class CPLocalizationEnglish extends ModLocalizationPackage {
  protected func DefineTexts() {
    this.Text("Cyberpsycho-Immuno-Name", "Immunosuppressant");
    this.Text("Cyberpsycho-Immuno-Desc", "Suppresses the body's rejection of cyberware for a while: the risk of a cyberpsychotic episode is lower (Cyberpsycho, Cyberpsychosis settings).");
  }
}
