#pragma once

#include <network/https_client_websocket/https_client_websocket.h>
#include <coroutine/event_base_manager.h>
#include <gateways/binance/binance_quoter/binance_quoter.h>

class BinanceQuoterSpot : public BinanceQuoter
{
private:
    std::string m_url = BINANCE_SPOT_REST_URL;
    std::string m_port = BINANCE_SPOT_REST_PORT;
    std::string m_ws_url = "ws-api.binance.com";
    std::string m_ws_port = "443";

    EpollBase* m_epoll_base = nullptr;

    // Websocket to get order data
    std::shared_ptr<HttpsClientWebsocket> m_websocket;
    void init_websocket();
    void subscribe_user_data_stream();

protected:
    virtual std::string& get_url() override;
    virtual std::string& get_port() override;

public:
    BinanceQuoterSpot(std::shared_ptr<AccountBase> account);
    ~BinanceQuoterSpot();

    virtual Task<Json> get_open_orders(std::string symbol) override;
    virtual Task<void> cancel_all(std::string symbol) override;
    virtual Task<Json> cancel(Order order) override;
    virtual Task<Json> place(Order order) override;

};
