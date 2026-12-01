//
//  ConcertCoordinatorView.swift
//  ConcertFeature
//
//  Created by on 6/16/26.
//  Copyright © 2026 Livith. All rights reserved.
//

import SwiftUI

import Domain
import LivithDesignSystem
import SetlistFeature
import SongFeature

public struct ConcertCoordinatorView: View {

    private let concertID: Int
    private let initialTab: SegmentedTabBarType.DetailTab
    private let initialSection: ConcertInfoSection?
    private let onTicketSiteReturn: () -> Void

    public init(
        concertID: Int,
        initialTab: SegmentedTabBarType.DetailTab = .artistDetail,
        initialSection: ConcertInfoSection? = nil,
        onTicketSiteReturn: @escaping () -> Void = {}
    ) {
        self.concertID = concertID
        self.initialTab = initialTab
        self.initialSection = initialSection
        self.onTicketSiteReturn = onTicketSiteReturn
    }

    public var body: some View {
        content
            .navigationDestination(for: ConcertRoute.self) { route in
                destinationView(for: route)
            }
    }

    @ViewBuilder
    private var content: some View {
        #if DEBUG
        if ConcertWebPreviewView.isEnabled {
            ConcertWebPreviewView(concertID: concertID, initialTab: initialTab, initialSection: initialSection)
        } else {
            nativeConcert
        }
        #else
        nativeConcert
        #endif
    }

    private var nativeConcert: some View {
        ConcertView(
            concertID: concertID,
            initialTab: initialTab,
            initialSection: initialSection,
            onTicketSiteReturn: onTicketSiteReturn
        )
    }

    @ViewBuilder
    private func destinationView(for route: ConcertRoute) -> some View {
        switch route {
        case .setlistDetail(let concertID, let setlistID):
            #if DEBUG
            SetlistWebView(concertID: concertID, setlistID: setlistID)
            #else
            SetlistDetailContainerView(
                concertID: concertID,
                setlistID: setlistID
            )
            #endif
        case .songLyrics(let songID, let setlistID, let songTitle):
            SongLyricsView(
                songID: songID,
                setlistID: setlistID,
                songTitle: songTitle
            )
        case .merchandiseDetail(let merchandiseList, let ticketingOfficeURL):
            MerchandiseDetailView(
                merchandiseList: merchandiseList,
                ticketingOfficeURL: ticketingOfficeURL,
                onTicketSiteReturn: onTicketSiteReturn
            )
        case .detail:
            EmptyView()
        }
    }
}
