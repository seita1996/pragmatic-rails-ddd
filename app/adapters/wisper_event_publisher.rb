class WisperEventPublisher
  include Wisper::Publisher

  def publish(delivery)
    broadcast(:lending_event, delivery)
  end
end
