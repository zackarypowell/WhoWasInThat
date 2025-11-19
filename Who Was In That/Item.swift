//
//  Item.swift
//  Who Was In That
//
//  Created by Zack Powell on 11/18/25.
//

import Foundation
import SwiftData

@Model
final class Item {
    var timestamp: Date
    
    init(timestamp: Date) {
        self.timestamp = timestamp
    }
}
