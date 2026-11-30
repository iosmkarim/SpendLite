//
//  KeyboardDone.swift
//  SpendLite
//

import SwiftUI
import UIKit

extension View {
    /// A "Done" button above the keyboard, and scrolling closes the keyboard.
    /// Number pads have no Return key and the description field uses Return for new lines,
    /// so without this the keyboard can hide the rest of the form on smaller iPhones.
    func keyboardDoneButton() -> some View {
        self
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("keyboard.done")
                }
            }
    }
}
